import AppKit
import RektileBlood

extension Controller {
    var shortcuts: [Shortcut] {
        guard input.includesSnapKeys else {
            if (input.apps ?? []).isEmpty { return primaryShortcuts }
            return primaryShortcuts + snapLayer.items.filter { $0.application != nil }
        }
        let existing = Set(primaryShortcuts.map(\.command))
        return primaryShortcuts + snapLayer.items.filter { !existing.contains($0.command) }
    }
    var currentShortcuts: [Shortcut] { shortcuts.filter { $0.mode == bindingMode } }
    var workspaceKey: String { engine.key(engine.page) }

    func workspaceTitle(_ page: UInt64) -> String {
        if aero != nil || page > UInt64(config.workspaces.count) {
            let name = engine.key(page)
            return name.count <= 2 ? "Workspace \(name)" : name
        }
        return config.name(for: page)
    }

    var effectiveRules: [AppRule] {
        let extra = aero?.appRules ?? []
        return ownRules + extra.filter { rule in !config.rules.contains { $0.bundleID == rule.bundleID } }
    }

    /// A keymap can have fewer workspaces than a rule asks for. The rest of
    /// that rule still applies.
    var ownRules: [AppRule] {
        config.rules.map { rule in
            var rule = rule
            if (rule.workspace ?? 0) > engine.names.count { rule.workspace = nil }
            return rule
        }
    }

    /// Where the active keymap comes from, as far as it is a file to edit.
    var profileFile: URL {
        (input.keymap == .personal ? try? AeroProfile.personalURL() : nil) ?? store.profileURL
    }

    func makeEngine() -> Engine {
        var value = config.makeEngine()
        if let aero { value.configure(aero) }
        input.applyProfileOptions(to: &value)
        return value
    }

    func loadProfile() throws {
        let (chosen, snapshot) = try store.readProfile()
        // Keep what the file says even if its keymap doesn't load. The next
        // change would otherwise replace saved layouts with nothing.
        inputRevision = snapshot
        input = chosen
        let imported = try AeroProfile.load(chosen.keymap)
        snapLayer = try SnapLayer.resolve(chosen, against: imported?.shortcuts ?? settings.shortcuts)
        aero = imported
    }

    func selectProfile(_ source: Keymap) throws {
        let imported = try AeroProfile.load(source)
        var choice = input
        choice.keymap = source
        try useProfile(choice, imported: imported)
    }

    /// Prepare a new model before releasing the old keymap. Transfer
    /// identities by workspace name so that changing profiles does not
    /// assign a different meaning to a slot like 0 or A.
    func useProfile(_ choice: InputProfile, imported: AeroProfile?, save: Bool = true) throws {
        let layer = try SnapLayer.resolve(choice, against: imported?.shortcuts ?? settings.shortcuts)
        var next = config.makeEngine()
        if let imported { next.configure(imported) }
        choice.applyProfileOptions(to: &next)
        let activeDisplays = displays.isEmpty ? [PreviewDesktop.display] : displays
        next.assign(activeDisplays, pins: imported?.pins ?? [])
        let observed = engine.tiles.map { tile in
            let key = engine.key(tile.page)
            let route = next.names.firstIndex(of: key).map { UInt64($0 + 1) } ?? 0
            return ObservedWindow(
                id: tile.id, frame: tile.home, route: route, app: tile.app,
                floating: !input.keymap.manual
                    && (tile.snap.page == 0 ? tile.floating : tile.snap.was_floating), sleeping: tile.sleeping,
                min_width: tile.min_width, min_height: tile.min_height)
        }
        let ordered = imported == nil ? activeDisplays : activeDisplays.sortedForTiling
        try next.observe(observed, areas: ordered.map(\.workArea), active: 0)
        if next.names.contains(workspaceKey) { try next.execute("workspace -- " + workspaceKey) }
        if engine.selected != 0 && next.tiles.contains(where: { $0.id == engine.selected && !$0.sleeping }) {
            try next.execute("raise \(engine.selected)")
        }
        if save && persistent { inputRevision = try store.saveProfile(choice, replacing: inputRevision) }
        // Another keymap is a way out of a problem with the previous one.
        if issueURL != nil && issueURL != store.url {
            settingsIssue = nil
            issueURL = nil
        }
        snapLayer = layer
        input = choice
        aero = imported
        focusRevision &+= 1
        engine = next
        history = History()
        // The same number can be another workspace now.
        arrivals = [:]
        arrangements = DisplayArrangements()
        bindingMode = "main"
        recording = nil
        revision &+= 1
        registerShortcuts()
        trackPointer()
        if isLive {
            apply(focus: false)
            scheduleScan(.applications)
        }
        if let warning = imported?.warnings.first { notify(warning) }
        onChange?()
    }

    func enterMode(_ name: String) throws {
        guard name == "main" || aero?.modes.contains(name) == true else {
            throw SettingsError("Unknown binding mode.")
        }
        bindingMode = name
        registerShortcuts()
        if name != "main"
            && !currentShortcuts.contains(where: {
                $0.sequence.contains("mode main") && !conflicts.contains($0.title)
            })
        {
            bindingMode = "main"
            registerShortcuts()
            throw SettingsError("This mode needs an available shortcut to return to Main.")
        }
        callback(aero?.onMode ?? [])
        onChange?()
    }

    func invoke(_ shortcut: Shortcut, activate: Bool, requireCurrent: Bool = true) throws {
        guard !requireCurrent || shortcut.mode == bindingMode else { throw EngineError.unavailable }
        guard shortcutDepth < 8 else { throw EngineError.invalidCommand }
        onBinding?(shortcut)
        shortcutDepth += 1
        defer { shortcutDepth -= 1 }
        var firstError: Error?
        // Always finish the chain. A failed join at a workspace boundary
        // still needs to run a trailing mode-main command.
        for command in shortcut.sequence {
            do {
                if command.contains(";") || command.contains("|") || command.contains("&&") {
                    _ = try evaluate(command, activate: activate)
                } else {
                    try dispatch(command, activate: activate)
                }
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        if let firstError { throw firstError }
    }

    func trigger(_ shortcut: Shortcut, activate: Bool) {
        logoutUntil = nil
        do {
            try invoke(shortcut, activate: activate)
            suggestWindows(after: shortcut.sequence.last ?? "")
        } catch {
            if (error as? EngineError) != .unavailable { notify(error.localizedDescription) }
        }
    }

    func handleLocalKey(_ event: NSEvent) -> Bool {
        guard !isLive, section == .workspace, recording == nil,
            let chord = Chord(keyCode: event.keyCode, flags: event.modifierFlags, modal: bindingMode != "main"),
            let action = currentShortcuts.first(where: { $0.keys == chord.name }),
            action.command != "pause"
        else { return false }
        trigger(action, activate: false)
        return true
    }

    func performNative(_ command: String) throws {
        let bytes = Array(command.utf8)
        var action = rektile_NativeAction()
        guard rt_native_action(bytes, bytes.count, &action), blood_last_trap_code() == 0,
            let first = command.split(separator: " ").first
        else { throw EngineError.invalidCommand }
        let verb = String(first)
        let full = verb == "macos-native-fullscreen"
        let implicit = action.window == 0
        let window = implicit ? (full && nativeFocus != 0 ? nativeFocus : engine.selected) : action.window
        guard let target = engine.tiles.first(where: { $0.id == window }),
            !target.sleeping || (full && fullscreen.contains(window))
        else { throw EngineError.unavailable }
        let ids: [UInt64]
        if action.others || action.display {
            ids = engine.visibleTiles.filter { action.display || $0.id != window }.map(\.id)
        } else {
            ids = [window]
        }
        guard !ids.isEmpty else { return }
        let desired: Bool? = action.fullscreen == 0 ? nil : action.fullscreen == 1
        if isPreview {
            if full {
                var request = "fullscreen --no-outer-gaps --window-id \(window)"
                if let desired { request += desired ? " on" : " off" }
                if action.fail_noop { request += " --fail-if-noop" }
                try dispatch(request, activate: false)
            } else {
                for id in ids {
                    if verb.hasPrefix("close") { preview.remove(id) } else { preview.minimize(id) }
                }
                try syncPreview()
            }
            return
        }
        guard isLive else { throw SettingsError("Resume tiling to control windows.") }
        if action.fail_noop && desired == fullscreen.contains(window) { throw EngineError.unavailable }
        let quit = action.quit_last
        let required = implicit && !action.display ? window : nil
        if let required {
            let front = desktop.frontmost()
            guard front == labels[required]?.pid || front == getpid() else { throw EngineError.unavailable }
        }
        Task { [weak self] in
            guard let self, self.isLive else { return }
            let failures = await self.server.performNative(
                verb, ids: ids, quitLast: quit, desired: desired, requireFocus: required)
            if !failures.isEmpty { self.notify("Some windows didn’t accept this action.") }
            self.scheduleScan(.structure)
        }
    }
}
