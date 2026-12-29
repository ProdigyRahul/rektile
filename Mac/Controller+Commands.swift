import AppKit
import RektileBlood

extension Controller {
    /// Read-only commands can be used in preview, in a key binding or by a
    /// local CLI. The caller supplies a single frame with no newline.
    func inspectCommand(_ command: String) throws -> String? {
        let words = command.split(separator: " ").map(String.init)
        guard let verb = words.first else { throw EngineError.invalidCommand }
        switch verb {
        case "list-plans": return savedPlans.map { $0.name + "\n" }.joined()
        case "list-exec-env-vars":
            return
                "AEROSPACE_FOCUSED_WORKSPACE=\(workspaceKey)\nAEROSPACE_PREV_WORKSPACE=\(engine.key(engine.session.previous))\n"
        case "config": return try queryConfig(words)
        case "debug-windows":
            let id = try targetID(words)
            guard let window = engine.tiles.first(where: { $0.id == id }) else { throw EngineError.unavailable }
            let fields = windowRow(window).filter { !$0.key.contains("path") && !$0.key.contains("title") }
            return String(decoding: try JSONEncoder().encode(fields), as: UTF8.self) + "\n"
        case "true": return ""
        case "false": throw EngineError.unavailable
        case "echo", "test", "test-not":
            let id = try targetID(words)
            let row = engine.tiles.first { $0.id == id }.map(windowRow) ?? workspaceRow(engine.page)
            if verb == "echo" {
                let inputs = words.dropFirst((words.firstIndex(of: "--") ?? 0) + 1)
                return inputs.map { word in
                    row.reduce(word) { text, value in
                        text.replacingOccurrences(of: "%{\(value.key)}", with: value.value)
                    }
                }.joined(separator: "\n") + "\n"
            }
            guard words.count >= 4, words[1].hasPrefix("%{"), words[1].hasSuffix("}"),
                let value = row[String(words[1].dropFirst(2).dropLast())]
            else { throw EngineError.invalidCommand }
            let pattern = words.dropFirst(3).joined(separator: " ")
            let match: Bool
            if words[2] == "=" {
                match = value == pattern
            } else if words[2] == "~=" {
                let expression = try NSRegularExpression(pattern: pattern, options: .caseInsensitive)
                match = expression.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) != nil
            } else {
                throw EngineError.invalidCommand
            }
            guard match == (verb == "test") else { throw EngineError.unavailable }
            return ""
        default:
            if verb.hasPrefix("list-") { return try list(command) }
            return nil
        }
    }

    private func targetID(_ words: [String]) throws -> UInt64 {
        guard let index = words.firstIndex(of: "--window-id") else { return engine.selected }
        guard words.indices.contains(index + 1), let id = UInt64(words[index + 1]),
            engine.tiles.contains(where: { $0.id == id })
        else { throw EngineError.unavailable }
        return id
    }

    func triggerBinding(_ words: [String], activate: Bool) throws {
        // The binding may stand before or after its mode.
        guard words.count == 4, let index = words.firstIndex(of: "--mode"), index == 1 || index == 2 else {
            throw EngineError.invalidCommand
        }
        let mode = words[index + 1]
        let name = index == 1 ? words[3] : words[1]
        let raw = Array(name.utf8)
        let layout = Array((aero?.preset ?? "qwerty").utf8)
        var buffer = [UInt8](repeating: 0, count: 96)
        let n = rt_chord(raw, raw.count, layout, layout.count, &buffer, 96)
        guard n <= buffer.count && blood_last_trap_code() == 0 else { throw EngineError.invalidCommand }
        let key = n > 0 ? String(decoding: buffer.prefix(Int(n)), as: UTF8.self) : name
        guard let item = shortcuts.first(where: { $0.keys == key && $0.mode == mode && $0.keys != "off" })
        else { throw SettingsError("No matching binding in that mode.") }
        try invoke(item, activate: activate, requireCurrent: false)
    }

    func moveMouse(_ request: String, failIfUnchanged: Bool = false) throws {
        guard let area = currentDisplay?.bounds else { throw EngineError.unavailable }
        let target: CGRect
        switch request {
        case "monitor-force-center", "monitor-lazy-center": target = area
        case "window-force-center", "window-lazy-center":
            guard let window = engine.selectedTile else { throw EngineError.unavailable }
            target = window.frame.rect
        default: throw EngineError.invalidCommand
        }
        guard isLive, desktop.controlsPointer else { return }
        if request.contains("-lazy-"), let point = CGEvent(source: nil)?.location, target.contains(point) {
            if failIfUnchanged { throw EngineError.unavailable }
            return
        }
        guard CGWarpMouseCursorPosition(CGPoint(x: target.midX, y: target.midY)) == .success else {
            throw EngineError.unavailable
        }
    }

    func runCallback(_ words: [String]) throws {
        if words.contains("on-focus-changed") {
            callback(aero?.onFocus ?? [])
            return
        }
        if words.contains("on-focused-monitor-changed") {
            if let mouse = aero?.mouse, !mouse.isEmpty {
                try moveMouse(String(mouse.dropFirst("move-mouse ".count)))
            }
            return
        }
        guard words.contains("on-window-detected") else { throw EngineError.invalidCommand }
        let all = words.contains("--for-every-window")
        let id = try targetID(words)
        let old = engine
        var next = old
        for tile in old.tiles where !tile.sleeping && (all || tile.id == id) {
            guard let label = labels[tile.id] else { continue }
            let rule: AeroProfile.Decision?
            if let local = config.rules.first(where: { $0.bundleID == label.bundleID }) {
                guard local.behavior != .ignore else { continue }
                rule = .init(page: local.workspace.map(UInt64.init), floating: local.behavior == .float)
            } else {
                rule = aero.flatMap {
                    matchRule($0, model: old, tile: tile, label: label, screens: displays, startup: false)
                }
            }
            if let page = rule?.page, page != tile.page {
                try next.execute("move-node-to-workspace --window-id \(tile.id) -- " + engine.key(page))
            }
            if let floating = rule?.floating, tile.floating != floating {
                try next.execute("layout --window-id \(tile.id) \(floating ? "floating" : "tiling")")
            }
        }
        history.record(old, "App rules")
        engine = next
        revision &+= 1
        if isLive { apply(focus: false) }
        rememberSoon()
        onChange?()
    }

    func dispatchHostCommand(_ command: String, activate: Bool) throws -> Bool {
        let words = command.split(separator: " ").map(String.init)
        guard let verb = words.first else { throw EngineError.invalidCommand }
        switch verb {
        case "window-plan":
            try applyPlan(named: String(command.dropFirst("window-plan ".count)), activate: activate)
        case "save-layout":
            let layout = try captureLayout(name: String(command.dropFirst("save-layout ".count)))
            try savePlan(layout)
        case "launch":
            guard words.count == 2, input.keymap == .omarchy else { throw EngineError.invalidCommand }
            try openApplication(words[1])
        case "open-app":
            guard words.count == 2 else { throw EngineError.invalidCommand }
            try showApplication(words[1], activate: activate)
        case "trigger-binding": try triggerBinding(words, activate: activate)
        case "run-callback": try runCallback(words)
        case "reload-config":
            guard
                words.dropFirst().allSatisfy({ ["--dry-run", "--no-gui", "--warnings-as-errors"].contains($0) })
            else { throw EngineError.invalidCommand }
            try reload(
                dryRun: words.contains("--dry-run"), rejectWarnings: words.contains("--warnings-as-errors"))
        case "move-mouse":
            guard let position = words.dropFirst().first(where: { !$0.hasPrefix("--") }) else {
                throw EngineError.invalidCommand
            }
            try moveMouse(position, failIfUnchanged: words.contains("--fail-if-noop"))
        case "enable":
            let wait = words.contains("--wait")
            guard words.count > 1, ["on", "off", "toggle"].contains(words[1]),
                !wait || words[1] == "on",
                words.dropFirst(2).allSatisfy({ $0 == "--wait" || $0 == "--fail-if-noop" })
            else { throw EngineError.invalidCommand }
            let pending = mode == .waiting
            let next = words[1] == "toggle" ? !(isLive || pending) : words[1] == "on"
            if !next && pending {
                cancelWaiting()
            } else if isLive == next || (pending && wait && !permissionGranted) {
                if words.contains("--fail-if-noop") { throw EngineError.unavailable }
            } else if next {
                guard persistent, !busy, !hasCompetitor, !unreadableSettings, wait || permissionGranted else {
                    throw EngineError.unavailable
                }
                start(prompt: false)
            } else {
                pause()
            }
        case "volume":
            let adjustment = OutputVolume.Adjustment(words)
            guard adjustment != .invalid else { throw EngineError.invalidCommand }
            guard isLive && desktop.controlsPointer else { throw EngineError.unavailable }
            try OutputVolume.perform(adjustment)
        case "quit-server":
            guard persistent else { throw EngineError.unavailable }
            // AppKit runs a nested loop for terminateLater. Enter it from
            // a run-loop timer so the main queue can finish restoration.
            Timer.scheduledTimer(withTimeInterval: 0.12, repeats: false) { _ in
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
        default: return false
        }
        return true
    }
}
