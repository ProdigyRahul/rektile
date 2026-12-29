import AppKit

/// Links cannot invoke the CLI, select arbitrary window IDs, launch an
/// application, save settings, install shortcuts or trigger native actions.
enum PlacementLink: Equatable {
    case custom(PlacementSpec)
    case saved(String)
    case action(String)

    static var scheme: String {
        #if REKTILE_BENCHMARK
            "rektile-benchmark"
        #else
            BuildInfo.debug ? "rektile-debug" : "rektile"
        #endif
    }

    init(_ url: URL) throws {
        guard url.absoluteString.utf8.count <= 2048,
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            components.scheme?.lowercased() == Self.scheme, components.path.isEmpty,
            components.user == nil, components.password == nil, components.port == nil,
            components.fragment == nil, let host = components.host?.lowercased(),
            ["window", "customwindowmanagementcommand", "layout"].contains(host)
        else { throw EngineError.invalidCommand }
        let valid: Set<String> = [
            "name", "position", "action", "absoluteWidth", "absoluteHeight", "relativeWidth",
            "relativeHeight", "absoluteXOffset", "relativeXOffset", "absoluteYOffset", "relativeYOffset",
        ]
        var fields: [String: String] = [:]
        for item in components.queryItems ?? [] {
            if item.name.isEmpty && item.value == nil { continue }
            guard valid.contains(item.name), fields[item.name] == nil, let text = item.value, !text.isEmpty,
                text.utf8.count <= 96, !text.contains(where: { $0.isNewline })
            else { throw EngineError.invalidCommand }
            fields[item.name] = text
        }
        if let name = fields["name"] {
            guard fields.count == 1 else { throw EngineError.invalidCommand }
            self = .saved(name)
            return
        }
        guard host != "layout", !fields.isEmpty else { throw EngineError.invalidCommand }
        if let action = fields["action"] {
            guard fields.count == 1,
                PlacementSpec.duplicate("snap " + action) != nil
                    || ["center", "restore", "maximize-height", "maximize-width", "reasonable"].contains(action)
            else { throw EngineError.invalidCommand }
            self = .action(action)
            return
        }
        func value(_ field: String, fallback: String) -> String {
            if let absolute = fields["absolute" + field] { return absolute }
            if let relative = fields["relative" + field] { return "r" + relative }
            return fallback
        }
        let requested = (fields["position"] ?? "top-left").lowercased()
            .replacingOccurrences(of: "-", with: "")
        guard
            let anchor = PlacementSpec.Anchor.allCases.first(where: {
                $0.rawValue.replacingOccurrences(of: "-", with: "") == requested
            })
        else { throw EngineError.invalidCommand }
        for (key, text) in fields where key != "position" {
            guard text.utf8.allSatisfy({ (48...57).contains($0) || [43, 45, 46].contains($0) }) else {
                throw EngineError.invalidCommand
            }
        }
        let spec = PlacementSpec(
            anchor: anchor, width: value("Width", fallback: "keep"),
            height: value("Height", fallback: "keep"), x: value("XOffset", fallback: "0"),
            y: value("YOffset", fallback: "0"))
        let check = Frame(x: 0, y: 0, w: 1440, h: 900)
        guard spec.frame(in: check, original: check) != nil else { throw EngineError.invalidCommand }
        self = .custom(spec)
    }
}

extension Controller {
    func receivePlacement(_ url: URL) async throws {
        guard isLive && input.snapping.allowLinks == true else {
            throw SettingsError("Window links require a live session and permission in Snapping options.")
        }
        let link = try PlacementLink(url)
        let target = engine.selected
        let token = focusRevision
        guard let pid = labels[target]?.pid, desktop.frontmost() == pid,
            await server.isFocused(target), desktop.frontmost() == pid,
            isLive, token == focusRevision, engine.selected == target, input.snapping.allowLinks == true
        else { throw SettingsError("The focused window changed. No windows were moved.") }
        switch link {
        case .custom(let spec): try dispatch("place-frame custom " + spec.arguments, activate: false)
        case .saved(let name): try applyPlan(named: name, activate: false, opens: false)
        case .action(let action): try dispatch("place-frame " + action, activate: false)
        }
    }
}
