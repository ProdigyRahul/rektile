import AppKit
import ApplicationServices
import Foundation
import os

/// AX observers can deliver multiple events before a placement returns.
/// Only compare identity between a request and the check of its result.
/// The lock never spans IPC.
final class FrameWrites: Sendable {
    private let active = OSAllocatedUnfairLock<[AXUIElement]>(uncheckedState: [])

    func begin(_ element: AXUIElement) {
        active.withLockUnchecked { $0.append(element) }
    }

    func end(_ element: AXUIElement) {
        active.withLockUnchecked { list in list.removeAll { CFEqual($0, element) } }
    }

    func contains(_ element: AXUIElement) -> Bool {
        active.withLockUnchecked { list in list.contains { CFEqual($0, element) } }
    }
}

/// Keep all Accessibility IPC away from the main thread so a slow target
/// cannot block rendering, keyboard shortcuts or the menu bar. Scans and
/// placements take turns. Within a placement each app has its own thread.
actor WindowServer {
    nonisolated let writes = FrameWrites()
    nonisolated let enhanced = EnhancedInterface()
    private nonisolated let queue = DispatchSerialQueue(
        label: "app.rektile.placement", qos: .userInitiated, autoreleaseFrequency: .workItem)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }
    nonisolated var placementExecutor: (any TaskExecutor)? {
        if #available(macOS 15.4, *) { return queue }
        return nil
    }

    private final class Tracked {
        let id: UInt64
        let owner: ApplicationInfo
        let floats: Bool
        /// Opened while tiling ran. Kept, as a scan can be discarded.
        var opened: Bool
        /// Changes when another native tab of the same window is selected.
        var element: AXUIElement
        var original: CGRect
        var movedByRektile = false
        var suspended = false
        /// The window exists, but its app does not list it: it is on another
        /// macOS Space, behind a fullscreen window or an unselected tab.
        var absentSince: ContinuousClock.Instant?
        /// The app did not answer the last scan.
        var stalled = false
        /// When Rektile last minimized the window to hide it.
        var minimizedAt: ContinuousClock.Instant?
        /// The app did not answer when this window was raised, so that may
        /// still happen once it wakes up.
        var raisedLate = false
        var sleeping = false
        var last: WindowSnapshot
        var parked: ParkedFrame?
        // A parked or paused window shows a temporary physical frame.
        // Preserve the last managed frame in memory until it is visible
        // again, even when an intermediate observer scan is cancelled.
        var resumeFrame: CGRect?
        var requested: CGRect?
        var adjusted: CGRect?
        var requestedAt = ContinuousClock.now
        /// How often the app undid the same frame right after accepting it.
        var bounces = 0
        var lowerWidth: Int32 = 0
        var lowerHeight: Int32 = 0

        var managedFrame: CGRect {
            if let resumeFrame { return resumeFrame }
            if let requested, let adjusted, adjusted.approximatelyEquals(last.rect) { return requested }
            return last.rect
        }

        func learnLimits(requested: CGRect, actual: CGRect) -> Bool {
            let previous = (lowerWidth, lowerHeight)
            if actual.width > requested.width + 3 {
                lowerWidth = Int32(actual.width.rounded(.up))
            } else if actual.width < CGFloat(lowerWidth) {
                lowerWidth = Int32(actual.width.rounded(.down))
            }
            if actual.height > requested.height + 3 {
                lowerHeight = Int32(actual.height.rounded(.up))
            } else if actual.height < CGFloat(lowerHeight) {
                lowerHeight = Int32(actual.height.rounded(.down))
            }
            return previous != (lowerWidth, lowerHeight)
        }

        /// A new tab can be listed a moment after the previous one leaves.
        func leftTile(at frame: CGRect) -> Bool {
            last.rect.approximatelyEquals(frame) && (absentSince.map { .now - $0 < .seconds(1) } ?? true)
        }

        init(
            id: UInt64, app: ApplicationInfo, element: AXUIElement, snapshot: WindowSnapshot, floats: Bool,
            opened: Bool
        ) {
            self.id = id
            self.owner = app
            self.floats = floats
            self.opened = opened
            self.element = element
            self.original = snapshot.rect
            self.last = snapshot
        }

        func restore(on displays: [Display]) -> Bool {
            guard movedByRektile || parked != nil else { return true }
            let home = displays.reachable(original, or: managedFrame)
            guard var current = element.snapshot() else { return false }
            if parked?.minimized == true && current.minimized {
                guard element.setFlag(kAXMinimizedAttribute, false) else { return false }
                current = element.snapshot() ?? current
            }
            guard !current.fullscreen else { return parked == nil }
            let result = element.place(home, from: current.rect)
            if result {
                movedByRektile = false
                parked = nil
                adjusted = nil
                requested = nil
            }
            return result
        }

        func record(at point: CGPoint) -> ParkedFrame {
            ParkedFrame(
                pid: owner.pid, launched: owner.launched, bundleID: owner.bundleID,
                original: original, parked: CGRect(origin: point, size: last.rect.size), minimized: false)
        }
    }

    private var entries: [UInt64: Tracked] = [:]
    private var nextID: UInt64 = 1
    private let journal: RecoveryJournal
    private let sessionIsVisible: @Sendable () -> Bool
    private var pendingRecovery: [ParkedFrame]
    private var expected: [ExpectedWindow] = []
    private var expectedUntil = ContinuousClock.now
    /// Processes that listed their windows since the last start.
    private var listedOnce: Set<ProcessIdentity> = []
    private var nextExpectedCheck = ContinuousClock.now
    private var missing: Set<UInt64> = []
    private let framesOfProcess: @Sendable (pid_t) -> [CGRect]
    private var opened = OpenedWindows()

    init(
        journal: RecoveryJournal,
        sessionIsVisible: @escaping @Sendable () -> Bool = { Accessibility.sessionIsVisible },
        framesOfProcess: @escaping @Sendable (pid_t) -> [CGRect] = { Accessibility.frames(of: $0) }
    ) {
        self.journal = journal
        self.sessionIsVisible = sessionIsVisible
        self.framesOfProcess = framesOfProcess
        self.pendingRecovery = journal.read()
    }

    private func recover(
        _ app: ApplicationInfo, _ window: AXUIElement, _ snapshot: WindowSnapshot, on displays: [Display]
    ) -> WindowSnapshot {
        guard let i = pendingRecovery.firstIndex(where: { $0.matches(app, snapshot) }) else { return snapshot }
        let marker = pendingRecovery[i]
        if marker.minimized && !window.setFlag(kAXMinimizedAttribute, false) { return snapshot }
        enhanced.pause(app.pid)
        if window.place(displays.reachable(marker.original, or: marker.original), from: snapshot.rect) {
            pendingRecovery.remove(at: i)
            return window.snapshot() ?? snapshot
        }
        return snapshot
    }

    /// Apps that macOS opens again after a login can take a while.
    func expect(_ windows: [ExpectedWindow], for time: Duration = .seconds(90)) {
        guard entries.isEmpty else { return }
        expected = windows
        expectedUntil = .now + time
        nextID = max(nextID, (windows.map(\.id).max() ?? 0) + 1)
    }

    /// Another macOS Space can show windows that were open all the time.
    func arriveOnSpace() { opened.startOver() }

    /// What quitting would restore, and the windows that are still missing.
    func origins() -> (frames: [UInt64: CGRect], waiting: [UInt64: SessionMemory.Window]) {
        (
            entries.mapValues(\.original),
            Dictionary(expected.map { ($0.id, $0.window) }, uniquingKeysWith: { $1 })
        )
    }

    private func claim(
        _ app: ApplicationInfo, _ rect: CGRect, floats: Bool, others: [CGRect], running: Set<ProcessIdentity>
    ) -> ExpectedWindow? {
        expected.match(
            app, rect, floats: floats, others: others, running: running, known: listedOnce.contains(app.process)
        ).map { expected.remove(at: $0) }
    }

    /// A window can be hidden, minimized, in fullscreen or on another macOS
    /// Space for hours. Keep its place for as long as macOS has the window.
    /// An app that is not running gets a limited time to open again.
    private func dropLostWindows(running: Set<ProcessIdentity>) {
        let late = .now > expectedUntil
        expected.removeAll { late && !running.contains($0.process) }
        guard !expected.isEmpty, .now >= nextExpectedCheck else { return }
        nextExpectedCheck = .now + .seconds(30)
        let present = Dictionary(grouping: expected.filter { running.contains($0.process) }, by: \.window.pid)
            .mapValues { framesOfProcess($0[0].window.pid) }
        // The window server can report a frame late, so one miss is no proof.
        let absent = expected.filter { item in
            running.contains(item.process)
                && present[item.window.pid]?.contains { item.offset($0) <= ExpectedWindow.exact } != true
        }.map(\.id)
        let gone = missing.intersection(absent)
        missing = Set(absent)
        expected.removeAll { gone.contains($0.id) }
    }

    private func persist() throws {
        let frames =
            pendingRecovery
            + entries.values.compactMap(\.parked).sorted { a, b in
                if a.pid == b.pid { return a.original.minX < b.original.minX }
                return a.pid < b.pid
            }
        try journal.save(frames)
    }

    private func append(
        _ entry: Tracked, sleeping: Bool, rule: AppRule?, inventory: inout Inventory
    ) {
        let owner = entry.owner
        entry.sleeping = sleeping
        // Never feed a parked corner back as a floating window's home.
        let rect = entry.resumeFrame ?? (entry.parked == nil ? entry.last.rect : entry.original)
        inventory.seen.append(
            ObservedWindow(
                id: entry.id, frame: Frame(rect), route: UInt64(clamping: rule?.workspace ?? 0),
                app: UInt32(clamping: owner.pid),
                floating: entry.floats || rule?.behavior == .float, sleeping: sleeping,
                opened: entry.opened, ruled: rule != nil,
                min_width: entry.lowerWidth, min_height: entry.lowerHeight))
        inventory.labels[entry.id] = WindowLabel(
            id: entry.id, name: owner.name, bundleID: owner.bundleID, pid: owner.pid)
    }

    func scan(apps: [ApplicationInfo], frontmost: pid_t?, rules: [AppRule], displays: [Display] = [])
        -> Inventory
    {
        var inventory = Inventory()
        var retained: [UInt64: Tracked] = [:]
        retained.reserveCapacity(entries.count)
        inventory.seen.reserveCapacity(entries.count)
        inventory.labels.reserveCapacity(entries.count)
        let byPID = Dictionary(grouping: entries.values, by: \.owner.pid)
        let recovering = !pendingRecovery.isEmpty
        var checkedSession = false
        let running = expected.isEmpty ? [] : Set(apps.map(\.process))
        pendingRecovery.removeAll { marker in
            !apps.contains { $0.pid == marker.pid && $0.launched == marker.launched }
        }
        opened.follow(apps)
        enhanced.forget(except: Set(apps.map(\.pid)))
        defer { enhanced.resume() }
        for app in apps {
            let rule = rules.first { $0.bundleID == app.bundleID }
            let previousForPID = byPID[app.pid] ?? []
            let old = previousForPID.first?.owner.launched == app.launched ? previousForPID : []
            if rule?.behavior == .ignore {
                if !old.isEmpty { enhanced.pause(app.pid) }
                for entry in old { _ = entry.restore(on: displays) }
                opened.ignore(app.pid)
                continue
            }
            let overview =
                app.hidden ? nil : AXUIElement.application(app.pid).overview(focus: frontmost == app.pid)
            let listed = overview?.windows
            let missing = old.filter { entry in
                listed?.contains { CFEqual($0, entry.element) } != true
            }
            var hidden = listed == nil ? [] : missing.filter { $0.element.status != .invalidUIElement }
            // Apps stop reporting windows behind the lock screen and while
            // the displays sleep. Nothing read then means that one closed.
            if !checkedSession, !app.hidden,
                hidden.count < missing.count || hidden.contains(where: { $0.absentSince == nil })
            {
                checkedSession = true
                guard sessionIsVisible() else {
                    inventory.unavailable = true
                    return inventory
                }
            }
            // A transient timeout is not evidence that all windows closed.
            // Keep the layout as it was until the app answers again.
            guard let windows = listed else {
                let stalled = !app.hidden && Accessibility.isRunning(app.pid)
                if stalled { inventory.incomplete = true }
                for entry in old {
                    entry.stalled = stalled
                    retained[entry.id] = entry
                    append(entry, sleeping: !stalled || entry.sleeping, rule: rule, inventory: &inventory)
                }
                continue
            }
            opened.read(windows, of: app.pid)
            enhanced.learn(overview?.enhanced == true, for: app.pid)
            var silent = false
            // CF equality identifies a window across scans. Keep the
            // cheaper linear path for applications with just a few windows.
            let indexed =
                old.count > 4
                ? Dictionary(old.map { ($0.element, $0) }, uniquingKeysWith: { first, _ in first }) : nil
            var focused = overview?.focused
            if let sheet = focused, !windows.contains(where: { CFEqual($0, sheet) }) {
                focused = sheet.parentWindow
            }
            var others: [CGRect] = []
            if expected.contains(where: { $0.window.bundleID == app.bundleID }) {
                for window in windows { AXUIElementSetMessagingTimeout(window, 0.12) }
                others = windows.compactMap { $0.snapshot()?.rect }
            }
            for window in windows {
                AXUIElementSetMessagingTimeout(window, 0.12)
                var previous = indexed == nil ? old.first { CFEqual($0.element, window) } : indexed?[window]
                guard !silent, var state = window.snapshot() else {
                    let status = silent ? .cannotComplete : window.status
                    silent = status == .cannotComplete
                    if silent { inventory.incomplete = true }
                    if let entry = previous {
                        entry.stalled = true
                        retained[entry.id] = entry
                        append(
                            entry, sleeping: entry.sleeping || !silent, rule: rule, inventory: &inventory)
                    }
                    continue
                }
                // Every native tab is a window of its own and only the
                // selected one is listed. The tab that takes over the frame
                // of one that just left also takes over its tile.
                if previous == nil || previous?.absentSince != nil,
                    let index = hidden.firstIndex(where: { $0.leftTile(at: state.rect) }),
                    previous != nil || window.movableWindow
                {
                    let tile = hidden[index]
                    if let known = previous {
                        // Both tabs had a tile before their windows merged.
                        known.element = tile.element
                        hidden[index] = known
                    } else {
                        hidden.remove(at: index)
                    }
                    tile.element = window
                    previous = tile
                }
                let before = previous?.last.rect
                if !pendingRecovery.isEmpty { state = recover(app, window, state, on: displays) }
                let entry: Tracked
                if let previous {
                    entry = previous
                    entry.last = state
                    entry.absentSince = nil
                    entry.stalled = false
                    if state.minimized, entry.parked == nil, let start = entry.minimizedAt,
                        .now - start < .seconds(2)
                    {
                        // Its workspace came back while it was still on its
                        // way to the Dock. The user did not put it there.
                        entry.minimizedAt = nil
                        _ = window.setFlag(kAXMinimizedAttribute, false)
                    }
                    if entry.suspended && !state.fullscreen && !state.minimized {
                        if !state.rect.approximatelyEquals(entry.original) { entry.resumeFrame = nil }
                        entry.original = state.rect
                        entry.suspended = false
                    }
                } else {
                    guard !state.minimized, !state.fullscreen, state.rect.width >= 120, state.rect.height >= 70,
                        let kind = window.kind
                    else { continue }
                    let floats = kind == .dialog
                    if let known = claim(app, state.rect, floats: floats, others: others, running: running) {
                        entry = Tracked(
                            id: known.id, app: app, element: window, snapshot: state, floats: floats,
                            opened: false)
                        inventory.returned[known.id] = known.home(for: app, at: state.rect)
                    } else {
                        entry = Tracked(
                            id: nextID, app: app, element: window, snapshot: state, floats: floats,
                            opened: opened.contains(window, of: app.pid))
                        nextID += 1
                        // A dialog opens over its parent, which may be hidden
                        // at the edge of the screen. Bring it into view.
                        let seen = displays.reachable(state.rect, or: state.rect)
                        if floats && seen != state.rect {
                            entry.original = seen
                            entry.resumeFrame = seen
                        }
                    }
                }
                let dormant = state.fullscreen || (state.minimized && entry.parked?.minimized != true)
                retained[entry.id] = entry
                append(entry, sleeping: dormant, rule: rule, inventory: &inventory)
                if state.fullscreen { inventory.fullscreen.insert(entry.id) }
                if let focused, CFEqual(focused, window) {
                    if entry.raisedLate { inventory.lateFocus = entry.id }
                    // AX can keep reporting a parked window as the focused
                    // window long after switching to an empty workspace.
                    if !dormant {
                        if entry.parked == nil {
                            inventory.active = entry.id
                            inventory.activeBefore = before
                        } else {
                            inventory.parkedFocus = entry.id
                        }
                    }
                    if state.fullscreen { inventory.nativeFocus = entry.id }
                }
            }
            if !expected.isEmpty && !silent { listedOnce.insert(app.process) }
            for entry in hidden where retained[entry.id] == nil {
                if entry.absentSince == nil { entry.absentSince = .now }
                retained[entry.id] = entry
                append(entry, sleeping: true, rule: rule, inventory: &inventory)
            }
        }
        if !expected.isEmpty {
            dropLostWindows(running: running)
            for item in expected {
                inventory.seen.append(
                    ObservedWindow(
                        id: item.id, frame: Frame(item.window.home), route: 0, app: 0,
                        floating: item.window.floating, sleeping: true, min_width: 0, min_height: 0))
            }
        }
        let lostParked = entries.values.contains { $0.parked != nil && retained[$0.id] == nil }
        entries = retained
        if recovering || lostParked { try? persist() }
        return inventory
    }

    /// Park windows of one app. All of them leave the screen before any is
    /// checked. Returns whether each one is hidden.
    private nonisolated func hide(_ windows: [(entry: Tracked, expected: ParkedFrame)], displays: [Display])
        -> [Bool]
    {
        let moved = windows.map { entry, expected in
            if entry.resumeFrame == nil { entry.resumeFrame = entry.managedFrame }
            entry.requested = nil
            entry.adjusted = nil
            entry.movedByRektile = true
            enhanced.pause(entry.owner.pid)
            // This move is measured below, so its own echo carries no news.
            writes.begin(entry.element)
            return entry.element.position(expected.parked.origin)
        }
        return zip(windows, moved).map { window, moved in
            let entry = window.entry
            let element = entry.element
            defer { writes.end(element) }
            var marker = window.expected
            func exposed(_ snapshot: WindowSnapshot) -> Bool {
                displays.contains {
                    let part = $0.bounds.intersection(snapshot.rect)
                    return !part.isNull && part.width > 8 && part.height > 8
                }
            }
            var answer = element.snapshot()
            if !moved, let seen = answer, exposed(seen), element.position(marker.parked.origin) {
                // It was only too busy to answer the first time.
                answer = element.snapshot()
            }
            guard let snapshot = answer else {
                // A busy app may still move the window. It would minimize it
                // just as late, and nothing would then bring it back.
                entry.parked = marker
                return moved
            }
            entry.last = snapshot
            marker.parked = snapshot.rect
            // Some apps or screen configurations clamp off-screen positions.
            // Minimize only that window, and remember that we own the change.
            if exposed(snapshot) {
                marker.minimized = element.setFlag(kAXMinimizedAttribute, true)
                if !marker.minimized {
                    entry.parked = marker
                    return false
                }
                entry.minimizedAt = .now
                entry.last = WindowSnapshot(rect: snapshot.rect, minimized: true, fullscreen: false)
            }
            entry.parked = marker
            return true
        }
    }

    /// A request that an app received but whose result nobody has read yet.
    private enum Request {
        case tile(CGRect)
        case frame(accepted: Bool)
    }

    private enum Answer {
        case settled(Bool)
        case asked(Request)
    }

    private nonisolated func ask(_ entry: Tracked, for frame: CGRect, visible: CGRect?, tiled: Bool) -> Answer {
        let element = entry.element
        if entry.parked?.minimized == true {
            if element.flag(kAXMinimizedAttribute) && !element.setFlag(kAXMinimizedAttribute, false) {
                return .settled(false)
            }
            if let actual = element.snapshot() { entry.last = actual }
        }
        let current = entry.last.rect
        if entry.parked == nil, entry.requested == frame, let adjusted = entry.adjusted,
            adjusted.approximatelyEquals(current)
        {
            entry.resumeFrame = nil
            return .settled(true)
        }
        if current.approximatelyEquals(frame) {
            entry.parked = nil
            entry.resumeFrame = nil
            return .settled(true)
        }
        // Some apps accept a frame and undo it a moment later. Accept
        // what such an app insists on instead of asking forever.
        let again = entry.parked == nil && entry.requested == frame
        entry.bounces = again && .now - entry.requestedAt < .seconds(1) ? entry.bounces + 1 : 0
        entry.requestedAt = .now
        let resized = !current.offsetBy(dx: frame.minX - current.minX, dy: frame.minY - current.minY)
            .approximatelyEquals(frame)
        if entry.bounces > (resized ? 3 : 8) {
            entry.adjusted = current
            entry.resumeFrame = nil
            return .settled(true)
        }
        enhanced.pause(entry.owner.pid)
        writes.begin(element)
        entry.movedByRektile = true
        if tiled, entry.parked == nil, let visible, visible.contains(current), visible.contains(frame),
            (current.width - frame.width) * (current.height - frame.height) < 0
        {
            element.requestTile(frame, from: current, in: visible)
            return .asked(.tile(visible))
        }
        // A dialog of a fixed size keeps it, even if it is too large.
        if entry.floats && element.settable(kAXSizeAttribute) != true {
            return .asked(.frame(accepted: element.position(frame.origin)))
        }
        return .asked(.frame(accepted: element.place(frame, from: current, visible: visible)))
    }

    /// Check what became of a request, and correct it if necessary.
    private nonisolated func settle(
        _ entry: Tracked, _ request: Request, for frame: CGRect, visible: CGRect?, tiled: Bool
    ) -> Bool {
        let element = entry.element
        defer { writes.end(element) }
        var measured = element.snapshot()
        var placed: Bool
        switch request {
        case .tile(let area):
            let tile = element.settleTile(frame, at: measured, in: area)
            placed = tile != nil
            measured = tile ?? element.snapshot()
        case .frame(let accepted):
            placed = accepted || (entry.floats && measured.map { !$0.minimized && !$0.fullscreen } ?? false)
        }
        // macOS can limit a window to the height of the display that it
        // is leaving. Once it has arrived, the full size fits.
        if tiled, let visible, !visible.contains(entry.last.rect), let short = measured?.rect,
            visible.contains(short.origin),
            frame.width - short.width > 24 || frame.height - short.height > 24
        {
            placed = element.place(frame, from: short, visible: visible)
            measured = element.snapshot()
        }
        // A busy app can apply a request after its reply timed out. Trust
        // the measured frame, and record it even if the request failed.
        let arrived =
            measured.map {
                !$0.minimized && !$0.fullscreen && $0.rect.approximatelyEquals(frame)
            } ?? false
        guard placed || arrived else {
            entry.last = measured ?? entry.last
            return false
        }
        let result = measured ?? WindowSnapshot(rect: frame, minimized: false, fullscreen: false)
        entry.last = result
        if entry.parked != nil, let visible, !visible.intersects(result.rect) { return false }
        entry.requested = frame
        entry.adjusted = result.rect
        entry.parked = nil
        entry.resumeFrame = nil
        return true
    }

    /// Apps answer independently, so each gets a thread of its own and a
    /// slow one delays only its own windows. An entry is never shared: the
    /// windows of one app stay together and in order.
    private nonisolated func perApp<Item, Result>(
        _ items: [Item], _ entry: (Item) -> Tracked, _ body: @escaping ([Item]) -> Result
    ) -> [Result] {
        var groups: [[Item]] = []
        var positions: [pid_t: Int] = [:]
        for item in items {
            let pid = entry(item).owner.pid
            if let position = positions[pid] {
                groups[position].append(item)
            } else {
                positions[pid] = groups.count
                groups.append([item])
            }
        }
        guard groups.count > 1 else { return groups.map(body) }
        var results = [Result?](repeating: nil, count: groups.count)
        results.withUnsafeMutableBufferPointer { results in
            let work = Work(groups: groups, results: results, body: body)
            DispatchQueue.concurrentPerform(iterations: groups.count) { work.run($0) }
        }
        return results.compactMap { $0 }
    }

    /// Each thread reads its own group and writes its own result, and the
    /// actor waits for all of them.
    private struct Work<Item, Result>: @unchecked Sendable {
        let groups: [[Item]]
        let results: UnsafeMutableBufferPointer<Result?>
        let body: ([Item]) -> Result

        func run(_ index: Int) {
            autoreleasepool { results[index] = body(groups[index]) }
        }
    }

    struct Report: Sendable {
        var refused: Set<String> = []
        var recoveryError = false
        var journalWrites = 0
        var focusPID: pid_t?
        var parkedFocusPID: pid_t?
        var limitsChanged = false
    }

    private func place(_ windows: [(tile: Tile, entry: Tracked)], screens: [WorkArea], report: inout Report) {
        let areas = Dictionary(screens.map { ($0.page, $0.area.rect) }, uniquingKeysWith: { first, _ in first })
        let parts = perApp(windows, \.entry) { self.placeApp($0, areas: areas) }
        for part in parts {
            report.refused.formUnion(part.refused)
            report.limitsChanged = report.limitsChanged || part.limitsChanged
        }
    }

    /// Send every request before reading any result. The last window arrives
    /// sooner, because it no longer waits for the others to be checked.
    private nonisolated func placeApp(_ windows: [(tile: Tile, entry: Tracked)], areas: [UInt64: CGRect])
        -> Report
    {
        var report = Report()
        let answers = windows.map { tile, entry in
            ask(entry, for: tile.frame.rect, visible: areas[tile.page], tiled: !tile.floating)
        }
        for ((tile, entry), answer) in zip(windows, answers) {
            let frame = tile.frame.rect
            let shown =
                switch answer {
                case .settled(let shown): shown
                case .asked(let request):
                    settle(entry, request, for: frame, visible: areas[tile.page], tiled: !tile.floating)
                }
            if !shown {
                report.refused.insert(entry.owner.name)
            } else if (!tile.floating || tile.snap.page != 0)
                && entry.learnLimits(requested: frame, actual: entry.last.rect)
            {
                report.limitsChanged = true
            }
        }
        return report
    }

    /// A repair follows a scan, so it leaves out apps that just failed to
    /// answer. A command still asks them, and they may comply later.
    func apply(
        _ model: Engine, displays: [Display], focus: Bool, frontmostOnEmpty: pid_t? = nil, repair: Bool = false
    ) -> Report {
        var report = Report()
        guard !Task.isCancelled, !displays.isEmpty else { return report }
        defer { enhanced.resume() }
        let visible = model.visiblePages
        var hiding: [(entry: Tracked, expected: ParkedFrame)] = []
        var returning: [(tile: Tile, entry: Tracked)] = []
        var arranging: [(tile: Tile, entry: Tracked)] = []
        var reconcile = false
        // A repair follows a scan that has dealt with these.
        if repair { for entry in entries.values where !entry.stalled { entry.raisedLate = false } }
        for tile in model.tiles where !tile.sleeping {
            guard let entry = entries[tile.id], !(repair && entry.stalled) else { continue }
            if visible.contains(tile.page) && !tile.state.concealed {
                if entry.parked != nil {
                    returning.append((tile, entry))
                } else {
                    arranging.append((tile, entry))
                }
                continue
            }
            let corner = displays.parking(entry.last.rect.size)
            if let prior = entry.parked {
                if prior.minimized && entry.last.minimized { continue }
                if !prior.minimized && entry.last.rect.approximatelyEquals(prior.parked)
                    && abs(prior.parked.minX - corner.x) < 8
                {
                    continue
                }
                // Keep both positions recoverable while reparking.
                reconcile = true
            }
            hiding.append((entry, entry.record(at: corner)))
        }
        // Unpark before hiding the outgoing page. The previous journal stays
        // on disk while old markers are in use.
        place(returning, screens: model.screens, report: &report)
        let resumed = returning.contains { $0.entry.parked == nil }
        if !hiding.isEmpty {
            do {
                let prior = entries.values.compactMap(\.parked)
                // One atomic commit covers the remaining parked windows
                // and every upcoming move, including a change of display.
                try journal.save(pendingRecovery + prior + hiding.map(\.expected))
                report.journalWrites += 1
            } catch {
                report.recoveryError = true
                return report
            }
        }
        let refused = perApp(hiding, \.entry) { group in
            zip(group, self.hide(group, displays: displays)).filter { !$0.1 }.map { $0.0.entry.owner.name }
        }
        report.refused.formUnion(refused.joined())
        if hiding.contains(where: { $0.entry.parked != $0.expected }) { reconcile = true }
        if reconcile || (resumed && hiding.isEmpty) {
            do {
                try persist()
                report.journalWrites += 1
            } catch { report.recoveryError = true }
        }
        place(arranging, screens: model.screens, report: &report)
        if focus, let entry = entries[model.selected], entry.parked == nil {
            report.focusPID = entry.owner.pid
            if entry.element.raise() {
                // Apps take requests in order, so this one came last.
                for other in entries.values where other.owner.pid == entry.owner.pid {
                    other.raisedLate = false
                }
            } else {
                entry.raisedLate = true
                report.refused.insert(entry.owner.name)
            }
        } else if focus, model.selected == 0, let pid = frontmostOnEmpty,
            entries.values.contains(where: { $0.owner.pid == pid && $0.parked != nil }),
            let focused = AXUIElement.application(pid).focusedWindow,
            entries.values.contains(where: {
                $0.owner.pid == pid && $0.parked != nil && CFEqual($0.element, focused)
            })
        {
            // A parked window can still receive keystrokes on an empty
            // page. Leave another display's visible focus untouched.
            report.parkedFocusPID = pid
        }
        return report
    }

    @discardableResult func restore(keepIdentities: Bool = false, displays: [Display] = []) -> Set<String> {
        var refused: Set<String> = []
        opened.startOver()
        defer { enhanced.resume() }
        for entry in entries.values {
            enhanced.pause(entry.owner.pid)
            let frame = entry.managedFrame
            entry.opened = false
            if entry.restore(on: displays) {
                entry.suspended = keepIdentities
                entry.resumeFrame = keepIdentities ? frame : nil
            } else {
                refused.insert(entry.owner.name)
            }
        }
        let parked = !pendingRecovery.isEmpty || entries.values.contains { $0.parked != nil }
        if parked { try? persist() } else { journal.remove() }
        if !keepIdentities {
            entries.removeAll()
            pendingRecovery = journal.read()
        }
        return refused
    }
}

extension WindowServer {
    func performNative(
        _ command: String, ids: [UInt64], quitLast: Bool, desired: Bool? = nil, requireFocus: UInt64? = nil
    ) async -> [UInt64] {
        if let id = requireFocus {
            guard let entry = entries[id],
                let focused = AXUIElement.application(entry.owner.pid).focusedWindow,
                CFEqual(entry.element, focused)
            else { return ids }
        }
        var refused: [UInt64] = []
        for id in ids {
            guard let entry = entries[id], entry.parked == nil, !entry.suspended,
                let current = entry.element.snapshot(), !current.minimized
            else {
                refused.append(id)
                continue
            }
            let didApply: Bool
            switch command {
            case "macos-native-minimize", "minimize-display":
                didApply = entry.element.setFlag(kAXMinimizedAttribute, true)
            case "macos-native-fullscreen":
                didApply =
                    desired == current.fullscreen
                    || entry.element.setFlag("AXFullScreen", desired ?? !current.fullscreen)
            case "close", "close-all-windows-but-current":
                if quitLast, let windows = AXUIElement.application(entry.owner.pid).windows,
                    windows.count == 1, let only = windows.first, CFEqual(only, entry.element)
                {
                    let pid = entry.owner.pid
                    let launch = entry.owner.launched
                    didApply = await MainActor.run {
                        guard let app = NSRunningApplication(processIdentifier: pid),
                            app.launchDate?.timeIntervalSince1970 == launch
                        else { return false }
                        return app.terminate()
                    }
                } else if let button = entry.element.attribute(kAXCloseButtonAttribute),
                    CFGetTypeID(button) == AXUIElementGetTypeID()
                {
                    didApply =
                        AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString) == .success
                } else {
                    didApply = false
                }
            default: didApply = false
            }
            if !didApply { refused.append(id) }
        }
        return refused
    }
}

extension WindowServer {
    /// Only query a PID already admitted by this desktop's inventory.
    /// A hidden, unrecognized or unavailable window is never a move target.
    func visibleFocus(in pid: pid_t) -> UInt64? {
        guard entries.values.contains(where: { $0.owner.pid == pid && !$0.suspended }),
            let focused = AXUIElement.application(pid).focusedWindow
        else { return nil }
        func visible(_ window: AXUIElement) -> UInt64? {
            entries.values.first {
                $0.owner.pid == pid && !$0.suspended && $0.absentSince == nil && $0.parked == nil
                    && !$0.last.fullscreen && !$0.last.minimized && CFEqual($0.element, window)
            }?.id
        }
        return visible(focused) ?? focused.parentWindow.flatMap(visible)
    }

    /// Raises windows of apps in the background, in this order. macOS keeps
    /// them below the focused window and does not activate their apps.
    func lift(_ ids: [UInt64], below focused: UInt64) {
        guard let front = entries[focused]?.owner.pid else { return }
        for id in ids {
            guard !Task.isCancelled, let entry = entries[id], entry.owner.pid != front, entry.parked == nil,
                !entry.suspended, !entry.stalled
            else { continue }
            AXUIElementPerformAction(entry.element, kAXRaiseAction as CFString)
        }
    }

    func isFocused(_ id: UInt64) -> Bool {
        guard let entry = entries[id], entry.parked == nil, !entry.suspended,
            let focused = AXUIElement.application(entry.owner.pid).focusedWindow
        else { return false }
        return CFEqual(focused, entry.element)
    }
}
