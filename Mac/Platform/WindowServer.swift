import AppKit
import ApplicationServices
import Foundation

/// AX objects never leave this actor. A slow target app cannot block
/// rendering, keyboard shortcuts or the menu bar.
actor WindowServer {
    private final class Tracked {
        let id: UInt64
        let owner: ApplicationInfo
        let element: AXUIElement
        var original: CGRect
        var movedByRaktile = false
        var suspended = false
        var last: WindowSnapshot
        var parked: ParkedFrame?
        // A parked or paused window shows a temporary physical frame.
        // Preserve the last managed frame in memory until it is visible
        // again, even when an intermediate observer scan is cancelled.
        var resumeFrame: CGRect?
        var requested: CGRect?
        var adjusted: CGRect?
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

        init(id: UInt64, app: ApplicationInfo, element: AXUIElement, snapshot: WindowSnapshot) {
            self.id = id
            self.owner = app
            self.element = element
            self.original = snapshot.rect
            self.last = snapshot
        }

        func restore() -> Bool {
            guard movedByRaktile || parked != nil else { return true }
            guard var current = element.snapshot() else { return false }
            if parked?.minimized == true && current.minimized {
                guard element.setFlag(kAXMinimizedAttribute, false) else { return false }
                current = element.snapshot() ?? current
            }
            guard !current.fullscreen else { return parked == nil }
            let result = element.place(original, from: current.rect)
            if result {
                movedByRaktile = false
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
    private var pendingRecovery: [ParkedFrame]

    init(journal: RecoveryJournal) {
        self.journal = journal
        self.pendingRecovery = journal.read()
    }

    private func recover(_ app: ApplicationInfo, _ window: AXUIElement, _ snapshot: WindowSnapshot)
        -> WindowSnapshot
    {
        guard let i = pendingRecovery.firstIndex(where: { $0.matches(app, snapshot) }) else { return snapshot }
        let marker = pendingRecovery[i]
        if marker.minimized && !window.setFlag(kAXMinimizedAttribute, false) { return snapshot }
        if window.place(marker.original, from: snapshot.rect) {
            pendingRecovery.remove(at: i)
            return window.snapshot() ?? snapshot
        }
        return snapshot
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
        // Never feed a parked corner back as a floating window's home.
        let rect = entry.resumeFrame ?? (entry.parked == nil ? entry.last.rect : entry.original)
        inventory.seen.append(
            ObservedWindow(
                id: entry.id, frame: Frame(rect), route: UInt64(clamping: rule?.workspace ?? 0),
                app: UInt32(clamping: owner.pid),
                floating: rule?.behavior == .float, sleeping: sleeping,
                min_width: entry.lowerWidth, min_height: entry.lowerHeight))
        inventory.labels[entry.id] = WindowLabel(
            id: entry.id, name: owner.name, bundleID: owner.bundleID, pid: owner.pid)
    }

    func scan(apps: [ApplicationInfo], frontmost: pid_t?, rules: [AppRule]) -> Inventory {
        var inventory = Inventory()
        var retained: [UInt64: Tracked] = [:]
        let recovering = !pendingRecovery.isEmpty
        pendingRecovery.removeAll { marker in
            !apps.contains { $0.pid == marker.pid && $0.launched == marker.launched }
        }
        for app in apps {
            let rule = rules.first { $0.bundleID == app.bundleID }
            let old = entries.values.filter { $0.owner.pid == app.pid && $0.owner.launched == app.launched }
            if rule?.behavior == .ignore {
                for entry in old { _ = entry.restore() }
                continue
            }
            let application = AXUIElement.application(app.pid)
            // A transient timeout is not evidence that all windows closed.
            guard !app.hidden, let windows = application.windows else {
                for entry in old {
                    retained[entry.id] = entry
                    append(entry, sleeping: true, rule: rule, inventory: &inventory)
                }
                continue
            }
            let focused = frontmost == app.pid ? application.focusedWindow : nil
            for window in windows {
                AXUIElementSetMessagingTimeout(window, 0.12)
                let previous = old.first { CFEqual($0.element, window) }
                guard var state = window.snapshot() else {
                    if let entry = previous {
                        retained[entry.id] = entry
                        append(entry, sleeping: true, rule: rule, inventory: &inventory)
                    }
                    continue
                }
                if !pendingRecovery.isEmpty { state = recover(app, window, state) }
                let entry: Tracked
                if let previous {
                    entry = previous
                    entry.last = state
                    if entry.suspended && !state.fullscreen && !state.minimized {
                        if !state.rect.approximatelyEquals(entry.original) { entry.resumeFrame = nil }
                        entry.original = state.rect
                        entry.suspended = false
                    }
                } else {
                    guard !state.minimized, !state.fullscreen, state.rect.width >= 120, state.rect.height >= 70,
                        window.movableWindow
                    else { continue }
                    entry = Tracked(id: nextID, app: app, element: window, snapshot: state)
                    nextID += 1
                }
                let dormant = state.fullscreen || (state.minimized && entry.parked?.minimized != true)
                retained[entry.id] = entry
                append(entry, sleeping: dormant, rule: rule, inventory: &inventory)
                if state.fullscreen { inventory.fullscreen.insert(entry.id) }
                if let focused, CFEqual(focused, window) {
                    if !dormant { inventory.active = entry.id }
                    if state.fullscreen { inventory.nativeFocus = entry.id }
                }
            }
        }
        let lostParked = entries.values.contains { $0.parked != nil && retained[$0.id] == nil }
        entries = retained
        if recovering || lostParked { try? persist() }
        return inventory
    }

    private func hide(_ entry: Tracked, corner: CGPoint, displays: [Display]) -> Bool {
        let element = entry.element
        if let marker = entry.parked {
            if marker.minimized && entry.last.minimized { return true }
            if !marker.minimized && entry.last.rect.approximatelyEquals(marker.parked)
                && abs(marker.parked.minX - corner.x) < 8
            {
                return true
            }
        }
        if entry.resumeFrame == nil { entry.resumeFrame = entry.managedFrame }
        entry.requested = nil
        entry.adjusted = nil
        var marker = entry.record(at: corner)
        entry.movedByRaktile = true
        let moved = element.position(corner)
        let snapshot = element.snapshot() ?? entry.last
        entry.last = snapshot
        marker.parked = snapshot.rect
        // Some apps or screen configurations clamp off-screen positions.
        // Minimize only that window, and remember that we own the change.
        let exposed = displays.contains {
            let part = $0.bounds.intersection(snapshot.rect)
            return !part.isNull && part.width > 8 && part.height > 8
        }
        if !moved || exposed {
            marker.minimized = element.setFlag(kAXMinimizedAttribute, true)
            if !marker.minimized {
                entry.parked = marker
                return false
            }
        }
        entry.parked = marker
        return true
    }

    private func show(_ entry: Tracked, at frame: CGRect, visible: CGRect?) -> Bool {
        let element = entry.element
        if entry.parked?.minimized == true && element.flag(kAXMinimizedAttribute) {
            guard element.setFlag(kAXMinimizedAttribute, false) else { return false }
        }
        let current = entry.last.rect
        if entry.parked == nil, entry.requested == frame, let adjusted = entry.adjusted,
            adjusted.approximatelyEquals(current)
        {
            entry.resumeFrame = nil
            return true
        }
        if !current.approximatelyEquals(frame) { entry.movedByRaktile = true }
        guard element.place(frame, from: current, visible: visible) else { return false }
        entry.parked = nil
        entry.resumeFrame = nil
        if !current.approximatelyEquals(frame) {
            let result = element.snapshot() ?? WindowSnapshot(rect: frame, minimized: false, fullscreen: false)
            entry.last = result
            entry.requested = frame
            entry.adjusted = result.rect
        }
        return true
    }

    struct Report: Sendable {
        var refused: Set<String> = []
        var recoveryError = false
        var focusPID: pid_t?
        var limitsChanged = false
    }

    func apply(_ model: Engine, displays: [Display], focus: Bool) -> Report {
        var report = Report()
        guard !Task.isCancelled, let edge = displays.max(by: { $0.bounds.maxX < $1.bounds.maxX }) else {
            return report
        }
        let corner = CGPoint(x: edge.bounds.maxX - 1, y: edge.bounds.maxY - 1)
        let visible = model.visiblePages
        let active = model.tiles.filter { !$0.sleeping }
        let hidden = active.filter { !visible.contains($0.page) || $0.state.concealed }
        let parkedBefore = entries.values.compactMap(\.parked)
        let newMarkers = hidden.compactMap { tile -> ParkedFrame? in
            guard let entry = entries[tile.id], entry.parked == nil else { return nil }
            return entry.record(at: corner)
        }
        if !newMarkers.isEmpty {
            // Preflight durable recovery before making any window inaccessible.
            do { try journal.save(pendingRecovery + parkedBefore + newMarkers) } catch {
                report.recoveryError = true
                return report
            }
        }
        for tile in hidden {
            guard let entry = entries[tile.id] else { continue }
            if !hide(entry, corner: corner, displays: displays) { report.refused.insert(entry.owner.name) }
        }
        for tile in active where visible.contains(tile.page) && !tile.state.concealed {
            guard let entry = entries[tile.id] else { continue }
            let usable = model.screens.first(where: { $0.page == tile.page })?.area.rect
            if !show(entry, at: tile.frame.rect, visible: usable) {
                report.refused.insert(entry.owner.name)
            } else if (!tile.floating || tile.snap.page != 0)
                && entry.learnLimits(requested: tile.frame.rect, actual: entry.last.rect)
            {
                report.limitsChanged = true
            }
        }
        if !newMarkers.isEmpty || parkedBefore != entries.values.compactMap(\.parked) {
            do { try persist() } catch { report.recoveryError = true }
        }
        if focus, let entry = entries[model.selected], entry.parked == nil {
            report.focusPID = entry.owner.pid
            if !entry.element.raise() { report.refused.insert(entry.owner.name) }
        }
        return report
    }

    @discardableResult func restore(keepIdentities: Bool = false) -> Set<String> {
        var refused: Set<String> = []
        for entry in entries.values {
            let frame = entry.managedFrame
            if entry.restore() {
                entry.suspended = keepIdentities
                entry.resumeFrame = keepIdentities ? frame : nil
            } else {
                refused.insert(entry.owner.name)
            }
        }
        try? persist()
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
    func isFocused(_ id: UInt64) -> Bool {
        guard let entry = entries[id], entry.parked == nil, !entry.suspended,
            let focused = AXUIElement.application(entry.owner.pid).focusedWindow
        else { return false }
        return CFEqual(focused, entry.element)
    }
}
