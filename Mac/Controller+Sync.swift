import AppKit

/// What has changed since the last scan. A scan takes this over, and gives it
/// back if its result cannot be used.
struct ScanRequest: Equatable {
    /// Displays, and applications that have to be observed.
    var desktop = false
    var applications = false
    var windows = false
    var focus = false
    var activated: pid_t?

    static let everything = Self(desktop: true, applications: true, windows: true)

    mutating func add(_ other: Self) {
        desktop = desktop || other.desktop
        applications = applications || other.applications
        windows = windows || other.windows
        focus = focus || other.focus
        activated = activated ?? other.activated
    }

    mutating func dropFocus() { (focus, activated) = (false, nil) }
}

extension Controller {
    private enum Outcome {
        case done
        /// Nothing was learned. The next event or repair asks again.
        case postponed
        case retry(DesktopEvents.Reason)
    }

    func scheduleScan(_ reason: DesktopEvents.Reason, immediately: Bool = false) {
        guard isLive else { return }
        if reason == .periodic {
            guard repairIsDue() else { return }
        } else {
            quietRepairs = 0
            followPointer()
        }
        // macOS queries LaunchServices for every process on each listing.
        // Notifications cover ordinary changes. Confirm once on the next
        // repair, then every 32 s.
        if immediately || reason == .applications || reason == .screens {
            request.desktop = true
            request.applications = true
            repairTicks = 0
        } else if reason == .structure {
            request.desktop = true
        } else if reason == .periodic {
            request.desktop = true
            if repairTicks == 1 || repairTicks.isMultiple(of: 8) { request.applications = true }
        }
        if case .activation(let pid) = reason {
            if returnsFocus(from: pid) { return }
            request.activated = pid
            if frontPID != pid {
                (previousPID, frontPID) = (frontPID, pid)
                updateShortcutsForFrontApp()
            }
            request.focus = true
            if unlistedPID == pid { unlistedPID = nil }
        } else if reason == .focus {
            request.focus = true
        } else {
            request.windows = true
        }
        if reason == .frame || reason == .size, NSEvent.pressedMouseButtons & 1 != 0 {
            if let point = CGEvent(source: nil)?.location {
                dragPath = (isDragging ? dragPath?.start ?? point : point, point)
            }
            isDragging = true
            // Its placement would pull the window out of the user's hand.
            scanTask?.cancel()
            edges.begin(self)
            edges.report(resized: reason == .size)
        }
        if immediately { request.focus = true }
        // One layout can generate dozens of AX events. A scan that is still
        // waiting covers them all, and none of them can put it off.
        let delay = immediately ? 0 : (reason == .screens ? 240 : request.focus ? 30 : 85)
        let deadline = ContinuousClock.now + .milliseconds(delay)
        if let scanDeadline, scanDeadline <= deadline, reason != .screens { return }
        scanDeadline = deadline
        if refreshTask != scanTask { refreshTask?.cancel() }
        refreshTask = Task { [weak self, running = scanTask] in
            if delay > 0 { try? await Task.sleep(until: deadline) }
            await running?.value
            await self?.startScan()
        }
    }

    /// Asked every four seconds. After three repairs in a row without any
    /// news, only every eighth one is due, until there is an event again.
    private func repairIsDue() -> Bool {
        guard desktop.sessionIsVisible() else {
            // Nothing can be arranged behind the lock screen or while the
            // displays sleep. The first repair after that is due at once.
            quietRepairs = 0
            pointerTask?.cancel()
            pointerTask = nil
            return false
        }
        followPointer()
        checkSecureInput()
        refreshProfileIfNeeded()
        repairTicks += 1
        // Without events, only a repair can tell what an app is doing.
        let reported = events.unobserved.isEmpty && blockedApps.isEmpty
        // An active event tap must not outlive the permission for long.
        guard quietRepairs < 3 || !reported || !permissionGranted || repairTicks.isMultiple(of: 8)
        else { return false }
        quietRepairs += 1
        return true
    }

    private func startScan() async {
        repeat {
            while !Task.isCancelled && NSEvent.pressedMouseButtons & 1 != 0 {
                try? await Task.sleep(for: .milliseconds(50))
            }
            // Only read focus once the last requested placement has settled.
            // A delayed frame notification can arrive while the AX actor is
            // busy, and a drag can begin.
            if request.focus { await writeTask?.value }
        } while !Task.isCancelled && NSEvent.pressedMouseButtons & 1 != 0
        guard isLive, !Task.isCancelled else { return }
        scanTask = refreshTask
        scanDeadline = nil
        let wanted = request
        reading = wanted
        request = ScanRequest()
        let outcome = await scan(wanted)
        if case .done = outcome { outdatedScans = 0 } else if let reading { request.add(reading) }
        reading = nil
        if case .retry(let reason) = outcome { scheduleScan(reason) }
        scanTask = nil
    }

    private func scan(_ wanted: ScanRequest) async -> Outcome {
        guard permissionGranted else {
            pause()
            notify("Tiling paused. Allow Rektile again in \(access.pane.path).")
            return .done
        }
        // Screen and application topology change on explicit notifications.
        // Coalescing a later frame event must not discard a pending refresh.
        let full = wanted.desktop || displays.isEmpty
        let screens = full ? desktop.displays().split(by: config.displays) : displays
        guard !screens.isEmpty else { return .postponed }
        // macOS moves the windows of a lost display right away, and AppKit
        // drops the display a moment later. Do not take that for a choice.
        if screens.count > 1, lostDisplayScans < 10, !screens.allSatisfy(desktop.isConnected) {
            lostDisplayScans += 1
            return .retry(.screens)
        }
        lostDisplayScans = 0
        let frontmost = desktop.frontmost()
        // An accessory app such as a launcher is never listed. Look it up
        // once per activation, not again for each event while it is in front.
        let refreshApps =
            wanted.applications || knownApps.isEmpty
            || (frontmost.map { pid in
                pid != getpid() && pid != unlistedPID && !knownApps.contains(where: { $0.pid == pid })
            } ?? false)
        // Most focus events only echo a window that Rektile just raised.
        // Ask for that one window before reading every window again.
        if !wanted.windows, !full, !refreshApps, fullscreen.isEmpty, let frontmost,
            !events.unobserved.contains(frontmost), !blockedApps.contains(where: { $0.pid == frontmost }),
            wanted.activated == nil || wanted.activated == frontmost
        {
            let requested = revision
            let focused = await server.visibleFocus(in: frontmost)
            guard isLive, !Task.isCancelled else { return .postponed }
            guard requested == revision else { return .retry(.structure) }
            if let focused, focused == engine.selected {
                confirmedFocus = focused
                returnedFocus = 0
                return .done
            }
        }
        let currentRevision = revision
        let apps = refreshApps ? await desktop.applications() : knownApps
        guard isLive, !Task.isCancelled else { return .postponed }
        let blocked = blockedProcesses(in: apps, renew: refreshApps)
        if refreshApps || full {
            let ignored = Set(config.rules.filter { $0.behavior == .ignore }.map(\.bundleID))
            events.watch(apps.filter { !ignored.contains($0.bundleID) && !blocked.contains($0.pid) })
        }
        if !expected.isEmpty {
            await server.expect(expected)
            expected = []
        }
        if changedSpace {
            changedSpace = false
            await server.arriveOnSpace()
        }
        let result = await server.scan(
            apps: apps.map { blocked.contains($0.pid) ? $0.leftAlone : $0 }, frontmost: frontmost,
            rules: ownRules, displays: screens)
        guard isLive else { return .postponed }
        returnedHomes.merge(result.returned) { $1 }
        if isDragging, draggedFrom == nil, let before = result.activeBefore {
            draggedFrom = (result.active, before)
        }
        guard !Task.isCancelled else { return .postponed }
        guard currentRevision == revision else { return .retry(.structure) }
        guard !result.unavailable else { return .postponed }
        // A newer focus event can contradict what was read, and a window can
        // still be on its way when the mouse button goes up. These events
        // have asked for the next scan, but do not wait for ever for one
        // that is up to date.
        if outdatedScans < 2, request.focus || (isDragging && request.windows) {
            outdatedScans += 1
            return .postponed
        }
        // Arrange the windows then, and still leave the focus to that scan.
        var wanted = wanted
        if request.focus {
            request.activated = request.activated ?? wanted.activated
            wanted.dropFocus()
        }
        do {
            let prior = engine
            var next = prior
            var activeID = (wanted.focus || isDragging) ? result.active : 0
            // Switching apps can reveal a parked window. An ordinary AX
            // focus echo or a notification from a different PID cannot. Nor
            // can macOS picking the next app after one quit or was hidden.
            if let pid = wanted.activated, pid == frontmost, result.parkedFocus != 0,
                result.labels[result.parkedFocus]?.pid == pid, !(previousPID.map(desktop.departed) ?? false)
            {
                activeID = result.parkedFocus
            }
            // Leaving a window that is still there for a hidden one of the
            // same app is a choice too, from its Window menu for example.
            if activeID == 0, wanted.focus, result.parkedFocus != 0, frontmost == frontPID,
                confirmedFocus != 0, confirmedFocus == prior.selected,
                result.labels[confirmedFocus]?.pid == frontmost,
                result.seen.contains(where: { $0.id == confirmedFocus && !$0.sleeping })
            {
                activeID = result.parkedFocus
            }
            // An app that macOS opens again after a login must not switch
            // the workspace when its window goes back to a hidden one.
            let returnedHidden =
                activeID != 0 && !needsStartup && returnedHomes[activeID] != nil
                && prior.tiles.contains { $0.id == activeID && !prior.visiblePages.contains($0.page) }
            if returnedHidden { activeID = 0 }
            // Nor must a raise that a busy app only now carries out.
            let lateFocus = prior.tiles.contains {
                $0.id == result.lateFocus && !prior.visiblePages.contains($0.page)
            }
            if lateFocus { activeID = 0 }
            // The keyboard must not stay in a window on a hidden workspace.
            // Ask once, since an app may refuse to give up its focus, and
            // not while the notice about a newly chosen app is on its way.
            let strayFocus =
                wanted.focus && result.parkedFocus != 0 && activeID != result.parkedFocus
                && returnedFocus != result.parkedFocus && frontmost == frontPID
            if strayFocus || result.parkedFocus == 0 { returnedFocus = result.parkedFocus }
            if full { next.assign(screens, pins: aero?.pins ?? []) }
            let ordered = aero == nil ? screens : screens.sortedForTiling
            var observed = result.seen
            var drop: DropTarget?
            if isDragging && desktop.controlsPointer,
                let point = CGEvent(source: nil)?.location,
                let original = prior.tiles.first(where: { $0.id == activeID && !$0.sleeping }),
                let index = observed.firstIndex(where: { $0.id == activeID }),
                Self.dragged(from: original.frame.rect, to: observed[index].frame.rect)
            {
                drop = edges.drop(at: point, on: self)
                if drop != nil { observed[index].frame = original.frame }
            }
            edges.stop()
            for (id, home) in returnedHomes { next.setHome(home, of: id) }
            returnedHomes = [:]
            observed = prior.keepingHiddenFloats(observed)
            let areas = ordered.map(\.workArea)
            try routeNewWindows(
                &observed, in: next, labels: result.labels, areas: areas, screens: screens)
            next.policy.float_new = config.floatNewWindows
            // Undo returns to what the windows would do without this.
            var unrestored: Engine?
            if full, config.restoreDisplays,
                var restored = arrangements.change(from: displays, to: screens, leaving: prior)
            {
                restored.assign(screens, pins: aero?.pins ?? [])
                let places = restored.placing(observed, from: next)
                try next.observe(observed, areas: areas, active: activeID)
                unrestored = next
                (next, observed, activeID) = (restored, places, 0)
                next.policy.float_new = config.floatNewWindows
            }
            try next.observe(observed, areas: areas, active: activeID)
            // Every write to these draws an open window again.
            if next.changed(since: prior) { engine = next }
            if !request.focus { confirmedFocus = result.active == engine.selected ? result.active : 0 }
            if labels != result.labels { labels = result.labels }
            if nativeFocus != result.nativeFocus { nativeFocus = result.nativeFocus }
            if fullscreen != result.fullscreen { fullscreen = result.fullscreen }
            if refreshApps {
                knownApps = apps
                launches = Dictionary(apps.map { ($0.pid, $0.launched) }, uniquingKeysWith: { $1 })
                unlistedPID = frontmost.flatMap { pid in
                    pid == getpid() || apps.contains { $0.pid == pid } ? nil : pid
                }
                // It may still become a regular app. Look again on the next repair.
                if unlistedPID != nil { repairTicks = 0 }
            }
            if full && displays != screens { displays = screens }
            if !History.survives(prior, engine) { history = History() }
            if let unrestored { history.record(unrestored, "Displays changed") }
            if isDragging {
                isDragging = false
                defer { (dragPath, draggedFrom) = (nil, nil) }
                if let drop {
                    engine = try drop.plan(engine, for: activeID, catalog: snapLayer.items)
                    history.record(prior, "Drag")
                } else if try !handleSnapped(result: result, prior: prior), try !handleResize(result: result) {
                    try handleDrop(result: result)
                }
            }
            if needsStartup {
                needsStartup = false
                callback(aero?.onStart ?? [])
            }
            if prior.selected != engine.selected || prior.page != engine.page {
                focusRevision &+= 1
                callback(aero?.onFocus ?? [])
            }
            if !prior.screens.isEmpty { followMonitor(from: prior.currentScreen?.id) }
            let refocus =
                !request.focus
                && (strayFocus || returnedHidden || lateFocus || unrestored != nil || engine.page != prior.page
                    || (engine.effective == .accordion && prior.selected != engine.selected))
            apply(focus: refocus, repair: true)
            learnHabits(since: prior, seen: result.seen)
            if drop != nil { suggestWindows() }
            if !engine.arranges(like: prior) { rememberSoon() }
            if result.incomplete || !result.seen.matches(lastSeen) { quietRepairs = 0 }
            lastSeen = result.seen
            onChange?()
            return .done
        } catch {
            notify(error.localizedDescription)
            reading?.dropFocus()
            return .postponed
        }
    }

    static func dragged(from original: CGRect, to frame: CGRect) -> Bool {
        abs(frame.width - original.width) < 4 && abs(frame.height - original.height) < 4
            && !frame.approximatelyEquals(original, tolerance: 4)
    }

    /// How far each border moved, in the order left, top, right, bottom. An
    /// app can also change its own size while a mouse button is down, so the
    /// pointer must have been on one of the borders that moved.
    static func draggedBorders(from old: CGRect, to new: CGRect, along path: (start: CGPoint, end: CGPoint))
        -> [Int]?
    {
        let before = [old.minX, old.minY, old.maxX, old.maxY]
        let after = [new.minX, new.minY, new.maxX, new.maxY]
        let moved = zip(after, before).map { abs($0 - $1) < 4 ? 0 : Int(($0 - $1).rounded()) }
        guard moved[0] == 0 || moved[2] == 0, moved[1] == 0 || moved[3] == 0 else { return nil }
        let held = moved.indices.contains { i in
            let (start, end) = i.isMultiple(of: 2) ? (path.start.x, path.end.x) : (path.start.y, path.end.y)
            return moved[i] != 0 && (abs(start - before[i]) <= 10 || abs(end - after[i]) <= 10)
        }
        return held ? moved : nil
    }

    /// A snapped window that is dragged away gets its earlier size back.
    private func handleSnapped(result: Inventory, prior: Engine) throws -> Bool {
        guard let start = draggedFrom, start.window == result.active, let path = dragPath,
            let tile = engine.tiles.first(where: { $0.id == start.window }), tile.floating, tile.snap.page != 0,
            let now = result.seen.first(where: { $0.id == tile.id })?.frame.rect
        else { return false }
        let moved = Self.dragged(from: start.frame, to: now)
        if moved && now.approximatelyEquals(start.frame, tolerance: 20) { return true }
        var action = "resized"
        if moved {
            action = "release \(Int(path.end.x)) \(Int(path.end.y))"
        } else if let borders = Self.draggedBorders(from: start.frame, to: now, along: path) {
            action += borders.map { " \($0)" }.joined()
        }
        let old = engine
        do { try engine.execute("snap \(action) --window-id \(tile.id)") } catch EngineError.unavailable {
            return true
        }
        // Resizing one window needs no undo step. Moving its neighbors does.
        let linked = zip(old.tiles, engine.tiles).contains {
            $0.id != tile.id && $0.frame.rect != $1.frame.rect
        }
        if moved || linked { history.record(prior, "Drag") }
        return true
    }

    /// Move the divider under a dragged border to where the border was let go.
    private func handleResize(result: Inventory) throws -> Bool {
        guard let path = dragPath, let before = draggedFrom?.frame, draggedFrom?.window == result.active,
            let tile = engine.selectedTile,
            tile.id == result.active, !tile.floating,
            let now = result.seen.first(where: { $0.id == tile.id })?.frame.rect,
            let borders = Self.draggedBorders(from: before, to: now, along: path)
        else { return false }
        let old = engine
        let distances = borders.map(String.init).joined(separator: " ")
        do { try engine.execute("grab edges \(distances) --window-id \(tile.id)") } catch EngineError
            .unavailable
        {
            // No other tile shares this border, so the window goes back.
            return true
        }
        history.record(old, "Resize")
        captureSettings()
        return true
    }

    /// Treat a title-bar drag across another tile as a swap. Native drag
    /// tracking comes from window events and the current button state.
    private func handleDrop(result: Inventory) throws {
        guard let tile = engine.selectedTile, !tile.floating,
            let moved = result.seen.first(where: { $0.id == tile.id }),
            abs(moved.frame.rect.width - tile.frame.rect.width) < 4,
            abs(moved.frame.rect.height - tile.frame.rect.height) < 4,
            !moved.frame.rect.approximatelyEquals(tile.frame.rect, tolerance: 20),
            // The pointer may already have moved on since the drop.
            let point = dragPath?.end
        else { return }
        let old = engine
        // Its menu bar and Dock belong to a display too.
        if let display = displays.first(where: { $0.bounds.contains(point) }),
            let screen = engine.screens.first(where: { $0.id == display.id && $0.page != engine.page })
        {
            try engine.execute("move-node-to-workspace --focus-follows-window -- " + engine.key(screen.page))
        } else if let target = engine.visibleTiles.first(where: {
            !$0.floating && $0.id != tile.id && $0.frame.rect.contains(point)
        }) {
            try engine.execute("swap \(tile.id) \(target.id)")
        } else {
            return
        }
        history.record(old, "Drag")
    }

    func apply(focus: Bool, repair: Bool = false) {
        guard isLive else { return }
        let focus = focus || placingFocus
        placingFocus = focus
        if focus {
            // A new explicit selection supersedes pending observer events.
            request.dropFocus()
            reading?.dropFocus()
        }
        writeTask?.cancel()
        let model = engine
        let screens = displays
        let outgoing = focus && model.selected == 0 ? desktop.frontmost() : nil
        // Send the immutable transaction straight to the serial AX actor.
        // Waiting for a second main run-loop turn here also waits behind
        // menu bar rendering, which is independent of placing a window.
        let server = self.server
        writeTask = Task.detached(executorPreference: server.placementExecutor, priority: .userInitiated) {
            [weak self] in
            guard !Task.isCancelled else { return }
            let report = await server.apply(
                model, displays: screens, focus: focus, frontmostOnEmpty: outgoing, repair: repair)
            if !Task.isCancelled { await self?.finishPlacement(report, repair: repair) }
        }
    }

    private func finishPlacement(_ report: WindowServer.Report, repair: Bool) {
        guard isLive, !Task.isCancelled else { return }
        placingFocus = false
        if report.recoveryError {
            pause()
            notify("Tiling paused. Rektile couldn’t save window recovery data.")
            return
        }
        defer {
            indicator.update(self)
            outline.update(self, placed: report.focusPID != nil && report.refused.isEmpty)
        }
        if report.limitsChanged { scheduleScan(.structure) }
        // The app may still apply a request that timed out, and its events
        // then look like echoes. Measure once more, but do not keep trying
        // with an app that always refuses.
        if !report.refused.isEmpty && !(repair && checkedRefusal) { scheduleScan(.structure) }
        checkedRefusal = !report.refused.isEmpty
        if !report.refused.isEmpty {
            notify("Couldn’t arrange \(report.refused.sorted().joined(separator: ", ")).")
        }
        // An activation received after this write was submitted is a
        // newer selection. Let its pending scan reveal the chosen window
        // instead of reactivating the app from the preceding placement.
        if let pid = request.activated ?? reading?.activated, desktop.frontmost() == pid { return }
        if let pid = report.focusPID, desktop.frontmost() != pid { desktop.activate(pid) }
        if let pid = report.parkedFocusPID, engine.selected == 0 && desktop.frontmost() == pid {
            desktop.focusEmptyWorkspace()
        }
    }

    func captureSettings() {
        guard aero == nil, !input.keymap.manual else { return }
        var draft = config
        draft.capture(engine)
        guard draft != config else { return }
        settings = ResolvedSettings(config: draft, shortcuts: settings.shortcuts)
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(280))
            if !Task.isCancelled { self?.flush() }
        }
    }

    @discardableResult private func save(_ draft: Preferences) throws -> ResolvedSettings {
        guard persistent else { return try ResolvedSettings.parse(draft.encoded()) }
        do {
            let result = try store.write(draft, replacing: fileRevision)
            fileRevision = result.revision
            savedConfig = draft
            return result.settings
        } catch let conflict as SettingsStore.WriteError {
            settingsIssue = conflict.localizedDescription
            issueURL = store.url
            throw conflict
        }
    }

    func flush() {
        guard persistent && !unreadableSettings && config != savedConfig else { return }
        do {
            try save(config)
        } catch { notify(error.localizedDescription) }
    }

    func editSettings(_ change: (inout Preferences) -> Void) throws {
        guard !unreadableSettings else {
            throw SettingsError("Fix the settings file and reload before saving changes.")
        }
        var draft = config
        change(&draft)
        let next = try save(draft)
        let rebind = next.shortcuts != settings.shortcuts
        let rescan = next.config.rules != config.rules
        let resplit = next.config.displays != config.displays
        settings = next
        savedConfig = config
        if rebind {
            snapLayer = try SnapLayer.resolve(input, against: primaryShortcuts)
            registerShortcuts()
        }
        if rescan {
            updateShortcutsForFrontApp()
            scheduleScan(.applications)
        }
        if resplit { scheduleScan(.screens, immediately: true) }
        onChange?()
    }

    func reload(dryRun: Bool = false, rejectWarnings: Bool = false) throws {
        let disk: SettingsStore.Revision
        let next: ResolvedSettings
        let chosen: InputProfile
        let snapshot: SettingsStore.Revision
        let imported: AeroProfile?
        let layer: SnapLayer
        var file = store.url
        do {
            if persistent {
                disk = try store.read()
                next = try disk.resolve()
                file = store.profileURL
                (chosen, snapshot) = try store.readProfile()
                if chosen.keymap == .personal, let own = try? AeroProfile.personalURL() { file = own }
                imported = try AeroProfile.load(chosen.keymap)
            } else {
                disk = fileRevision
                next = settings
                chosen = input
                snapshot = inputRevision
                imported = aero
            }
            layer = try SnapLayer.resolve(chosen, against: imported?.shortcuts ?? next.shortcuts)
            if rejectWarnings, let warning = imported?.warnings.first { throw SettingsError(warning) }
        } catch {
            if !dryRun {
                settingsIssue = error.localizedDescription
                issueURL = file
            }
            throw error
        }
        if dryRun { return }
        var staged = engine
        let rebuild =
            input.keymap != chosen.keymap || (imported.map { !staged.names.starts(with: $0.names) } ?? false)
        if !rebuild {
            if let imported {
                staged.refreshPolicy(imported)
            } else if !chosen.keymap.manual {
                for (i, desk) in next.config.workspaces.enumerated() {
                    staged.desks[i].layout = desk.arrangement.id
                    staged.desks[i].ratio = desk.ratio
                }
                staged.session.margin = next.config.margin
                staged.session.smart = next.config.smart
                staged.session.gap = next.config.gap
            }
            staged.session.solo = next.config.soloWidth
            chosen.applyProfileOptions(to: &staged)
            staged.assign(displays, pins: imported?.pins ?? [])
            if !staged.screens.isEmpty { try staged.execute("refresh-layout") }
        }
        let previous = settings
        let resplit = next.config.displays != config.displays
        settings = next
        if rebuild {
            do { try useProfile(chosen, imported: imported, save: false) } catch {
                settings = previous
                throw error
            }
        } else {
            engine = staged
            aero = imported
            input = chosen
            snapLayer = layer
            if imported?.modes.contains(bindingMode) != true { bindingMode = "main" }
            history = History()
            arrivals = [:]
            revision &+= 1
            registerShortcuts()
            trackPointer()
            if isLive {
                apply(focus: false)
                scheduleScan(.applications)
            }
        }
        if resplit { scheduleScan(.screens, immediately: true) }
        saveTask?.cancel()
        fileRevision = disk
        inputRevision = snapshot
        settingsIssue = nil
        issueURL = nil
        message = imported?.warnings.first
        savedConfig = config
        onChange?()
    }

    func revealConfig() {
        do {
            let file = issueURL ?? configURL
            if file == configURL && !FileManager.default.fileExists(atPath: file.path) { try save(config) }
            NSWorkspace.shared.activateFileViewerSelecting([file])
        } catch { notify(error.localizedDescription) }
    }

    func reply(to command: String) -> String {
        var data: [String: Any] = ["ok": true]
        do {
            if let text = try evaluateRequest(command) {
                data["stdout"] = text
            } else if command == "windows" {
                data["windows"] = engine.tiles.filter { labels[$0.id] != nil }.map { tile -> [String: Any] in
                    [
                        "id": tile.id, "app": labels[tile.id]?.name ?? "Window",
                        "workspace": aero == nil ? (tile.page as Any) : engine.key(tile.page),
                        "floating": tile.floating, "sleeping": tile.sleeping,
                        "concealed": tile.state.concealed, "pinned": tile.state.layer == 1,
                        "scratchpad": tile.state.layer >= 2, "pseudo": tile.state.pseudo,
                        "frame": [tile.frame.x, tile.frame.y, tile.frame.w, tile.frame.h],
                    ]
                }
            } else if command != "status" {
                logoutUntil = nil
                try dispatch(command, activate: true)
            }
            data["version"] = BuildInfo.version
            data["build"] = BuildInfo.build
            data["debug"] = BuildInfo.debug
            data["mode"] = mode.rawValue
            if command == "status" {
                data["accessibility"] = permissionGranted
                data["blockedApps"] = blockedApps.count
                data["conflicts"] = conflicts.count
                data["workspaces"] = engine.names.count
                data["profileWarnings"] = aero?.warnings.count ?? 0
                data["savedLayouts"] = savedPlans.count
            }
            data["workspace"] = aero == nil ? (engine.page as Any) : workspaceKey
            data["profile"] = input.keymap.rawValue
            data["bindingMode"] = bindingMode
            data["bindings"] = currentShortcuts.filter { $0.keys != "off" }.count
            data["snapEdges"] = input.snapEdges
            data["skippedSnapKeys"] = snapLayer.skipped
            data["layout"] = engine.workspace.scrolling ? "scrolling" : engine.arrangement.name
            data["effectiveLayout"] = engine.effective.name
            data["focused"] = engine.selected
            data["displays"] = engine.screens.map {
                ["id": $0.id as Any, "workspace": aero == nil ? ($0.page as Any) : engine.key($0.page)]
            }
            data["gap"] = engine.session.gap
            data["margin"] = engine.session.margin
        } catch {
            data = ["ok": false, "error": error.localizedDescription, "stderr": error.localizedDescription]
        }
        guard let json = try? JSONSerialization.data(withJSONObject: data, options: [.sortedKeys]) else {
            return #"{"ok":false,"error":"Cannot encode reply."}"#
        }
        return String(decoding: json, as: UTF8.self)
    }
}
