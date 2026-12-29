import AppKit
import RektileBlood

extension Controller {
    typealias Row = [String: String]

    func list(_ request: String) throws -> String {
        let family = String(request.prefix(while: { $0 != " " }))
        let rows: [Row]
        switch family {
        case "list-windows":
            rows = engine.tiles.filter { !$0.sleeping }.map(windowRow)
                .sorted { ($0["app-name"] ?? "") < ($1["app-name"] ?? "") }
        case "list-workspaces":
            let all = engine.pages.map(workspaceRow)
            // The same order as `workspace next`.
            rows =
                engine.policy.dwindle
                ? all
                : all.sorted {
                    ($0["workspace"] ?? "").compare($1["workspace"] ?? "", options: .numeric)
                        == .orderedAscending
                }
        case "list-monitors":
            rows = engine.screens.map { screen in
                var fields = screenRow(screen.id)
                fields["focused"] = String(screen.page == engine.page)
                fields["workspace"] = engine.key(screen.page)
                return fields
            }
        case "list-modes":
            rows = (aero?.modes ?? ["main"]).sorted().map {
                ["mode-id": $0, "focused": String($0 == bindingMode)]
            }
        case "list-apps":
            var seen = Set<String>()
            rows = engine.tiles.compactMap { tile in
                let fields = applicationRow(tile)
                let key = (fields["app-bundle-id"] ?? "") + "/" + (fields["app-pid"] ?? "")
                return seen.insert(key).inserted ? fields : nil
            }.sorted { ($0["app-name"] ?? "") < ($1["app-name"] ?? "") }
        case "list-bindings":
            rows = shortcuts.map {
                [
                    "mode-id": $0.mode, "binding": $0.keys, "command": $0.sequence.joined(separator: " ; "),
                    "focused": String($0.mode == bindingMode),
                ]
            }
        default: throw EngineError.invalidCommand
        }
        let bytes = [UInt8](try JSONEncoder().encode(rows))
        let action = Array(request.utf8)
        let capacity = 1_048_576
        // Most replies fit in a page. Leave the rest of the limit untouched.
        let buffer = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: capacity)
        defer { buffer.deallocate() }
        let n = rt_query(bytes, bytes.count, action, action.count, buffer.baseAddress, capacity)
        let trap = blood_last_trap_code()
        guard trap == 0 else { throw EngineError.trap(trap) }
        guard n >= -capacity && n <= capacity + 1 && n != 0 else {
            throw SettingsError("Query exceeds the output limit. Narrow the filter.")
        }
        let output = UnsafeBufferPointer(rebasing: buffer[..<Int(n < 0 ? -n : n - 1)])
        if n < 0 { throw SettingsError(String(decoding: output, as: UTF8.self)) }
        return String(decoding: output, as: UTF8.self)
    }

    private func screenRow(_ id: UInt64) -> Row {
        let pos = engine.screens.firstIndex { $0.id == id } ?? 0
        let native = displays.firstIndex { $0.id == id } ?? 0
        let screen = displays.first { $0.id == id }
        let underPointer =
            !isPreview && screen?.bounds.contains(CGEvent(source: nil)?.location ?? .zero) == true
        return [
            "monitor-id": String(pos + 1), "monitor-name": screen?.name ?? "Display",
            "monitor-appkit-nsscreen-screens-id": String(native + 1),
            "monitor-is-main": String(native == 0), "monitor-is-mouse": String(underPointer),
            "monitor-is-focused": String(engine.currentScreen?.id == id),
            "monitor-is-visible": "true",
        ]
    }

    func workspaceRow(_ page: UInt64) -> Row {
        let desk = engine.desks[Int(page) - 1]
        let owner = engine.screens.first(where: { $0.page == page })?.id ?? desk.owner
        var result = screenRow(owner == 0 ? engine.policy.primary : owner)
        result["workspace"] = engine.key(page)
        result["workspace-is-visible"] = String(engine.visiblePages.contains(page))
        result["workspace-is-empty"] = String(!engine.tiles.contains { $0.page == page && !$0.sleeping })
        result["workspace-is-focused"] = String(page == engine.page)
        result["workspace-root-container-layout"] = layoutName(desk.layout)
        result["focused"] = String(page == engine.page)
        return result
    }

    private func applicationRow(_ tile: Tile) -> Row {
        let label = labels[tile.id]
        let app = (label?.pid ?? 0) > 0 ? NSRunningApplication(processIdentifier: label?.pid ?? 0) : nil
        return [
            "app-name": label?.name ?? "Window", "app-bundle-id": label?.bundleID ?? "",
            "app-pid": String(label?.pid ?? 0), "app-is-hidden": String(app?.isHidden ?? false),
            "app-bundle-path": app?.bundleURL?.path ?? "", "app-exec-path": app?.executableURL?.path ?? "",
        ]
    }

    private func layoutName(_ code: UInt64) -> String {
        switch code {
        case 2: "h_tiles"
        case 3: "v_tiles"
        case 6: "h_accordion"
        case 7: "v_accordion"
        case 8: "group"
        default: Arrangement(rawValue: code)?.name ?? "tiles"
        }
    }

    func windowRow(_ tile: Tile) -> Row {
        let desk = engine.desks[Int(tile.page) - 1]
        let style = engine.groups.first { $0.id == tile.parent }?.style ?? desk.layout
        var fields = workspaceRow(tile.page)
        fields.merge(applicationRow(tile)) { _, value in value }
        fields["window-id"] = String(tile.id)
        fields["window-title"] = ""
        fields["window-is-pinned"] = String(tile.state.layer == 1)
        fields["window-is-scratchpad"] = String(tile.state.layer >= 2)
        fields["window-is-pseudo"] = String(tile.state.pseudo)
        fields["window-is-visible"] = String(
            engine.visiblePages.contains(tile.page) && !tile.state.concealed && !tile.sleeping)
        fields["window-group"] = style == 8 ? String(tile.parent) : ""
        fields["window-is-fullscreen"] = String(desk.zoomed == tile.id)
        fields["window-layout"] = tile.floating ? "floating" : layoutName(style)
        fields["window-parent-container-layout"] = fields["window-layout"]
        fields["window-x"] = String(tile.frame.x)
        fields["window-y"] = String(tile.frame.y)
        fields["window-width"] = String(tile.frame.w)
        fields["window-height"] = String(tile.frame.h)
        fields["focused"] = String(engine.selected == tile.id)
        return fields
    }

    func queryConfig(_ words: [String]) throws -> String {
        let modes = aero?.modes ?? ["main"]
        if words.contains("--config-path") {
            switch input.keymap {
            case .personal: return try AeroProfile.personalURL().path + "\n"
            case .omarchy: return try AppResource.url("Omarchy", "toml").path + "\n"
            case .aerospace: return try AeroProfile.stockURL().path + "\n"
            case .rektile: return configURL.path + "\n"
            case .rectangle, .spectacle: return store.profileURL.path + "\n"
            }
        }
        if words.contains("--major-keys") { return "mode\n" }
        func notation(_ item: Shortcut) -> String {
            item.keys.replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "escape", with: "esc")
                .replacingOccurrences(of: "return", with: "enter")
        }
        if words.contains("--all-keys") {
            return shortcuts.map { "mode.\($0.mode).binding.\(notation($0))\n" }.sorted().joined()
        }
        guard let get = words.firstIndex(of: "--get"), words.indices.contains(get + 1) else {
            throw EngineError.invalidCommand
        }
        let path = words[get + 1].components(separatedBy: ".")
        let result: Any
        if path == ["mode"] {
            result = modes
        } else {
            guard path.count >= 2 && path[0] == "mode", modes.contains(path[1]) else {
                throw EngineError.invalidCommand
            }
            let items = shortcuts.filter { $0.mode == path[1] && $0.keys != "off" }
            if path.count == 2 {
                result = ["binding"]
            } else if path.count == 3 && path[2] == "binding" {
                if words.contains("--keys") {
                    result = items.map(notation).sorted()
                } else {
                    result = Dictionary(
                        items.map { (notation($0), $0.sequence) }, uniquingKeysWith: { first, _ in first })
                }
            } else if path.count == 4 && path[2] == "binding",
                let item = items.first(where: { notation($0) == path[3] })
            {
                result = item.sequence
            } else {
                throw EngineError.invalidCommand
            }
        }
        if let array = result as? [String], !words.contains("--json") {
            return array.joined(separator: "\n") + "\n"
        }
        return String(
            decoding: try JSONSerialization.data(withJSONObject: result, options: .sortedKeys), as: UTF8.self)
            + "\n"
    }
}
