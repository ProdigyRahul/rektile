import AppKit
import RektileBlood

extension AeroProfile {
    struct Condition: Sendable {
        let kind: String
        let field: String
        let value: String
        private let pattern: NSRegularExpression?

        init(reading input: inout EngineReader) throws {
            var kind = ""
            var field = ""
            var value = ""
            try input.object(3) { name, item in
                switch name {
                case "kind": kind = try item.string()
                case "field": field = try item.string()
                case "value": value = try item.string()
                default: return false
                }
                return true
            }
            self.kind = kind
            self.field = field
            self.value = value
            pattern = kind == "~=" ? try NSRegularExpression(pattern: value, options: .caseInsensitive) : nil
        }

        func fact(_ fields: [String: String]) -> UInt8 {
            switch kind {
            case "false": return 0
            case "true": return 1
            case "&&": return 2
            case "||": return 3
            case "!": return 4
            default:
                guard let actual = fields[field] else { return 0 }
                if let pattern {
                    let range = NSRange(actual.startIndex..., in: actual)
                    return pattern.firstMatch(in: actual, range: range) != nil ? 1 : 0
                }
                return actual == value ? 1 : 0
            }
        }
    }

    struct Decision: Equatable {
        let page: UInt64?
        let floating: Bool?
    }

    func match(_ fields: [String: String]) -> Decision? {
        var bytes: [UInt8] = []
        for rule in routes {
            for clause in rule.conditions { bytes.append(clause.fact(fields)) }
            let workspace = names.firstIndex(of: rule.workspace).map { UInt8($0 + 1) } ?? 0
            bytes.append(5)
            bytes.append(rule.setLayout ? (rule.floating ? 2 : 1) : 0)
            bytes.append(workspace)
            bytes.append(rule.more ? 1 : 0)
        }
        let result = rt_window_rule(bytes, bytes.count)
        guard blood_last_trap_code() == 0, result & 1024 != 0 else { return nil }
        let page = result & 255
        let layout = (result >> 8) & 3
        return Decision(page: page == 0 ? nil : page, floating: layout == 0 ? nil : layout == 2)
    }
}

extension Controller {
    func setFloatNewWindows(_ enabled: Bool) {
        do { try editSettings { $0.floatNewWindows = enabled } } catch { notify(error.localizedDescription) }
    }

    /// Determine each new window's natural monitor and workspace using a
    /// staged engine. Only the final decision reaches the live model. Local
    /// user rules take precedence over imported callbacks for the same app.
    func routeNewWindows(
        _ observed: inout [ObservedWindow], in model: Engine, labels: [UInt64: WindowLabel],
        areas: [WorkArea], screens: [Display]
    ) throws {
        guard let profile = aero, !profile.routes.isEmpty else { return }
        let existing = Set(model.tiles.map(\.id))
        let new = observed.indices.filter { index in
            guard !existing.contains(observed[index].id), !observed[index].sleeping,
                let label = labels[observed[index].id]
            else { return false }
            return !config.rules.contains { $0.bundleID == label.bundleID }
        }
        guard !new.isEmpty else { return }
        var staged = model
        try staged.observe(observed, areas: areas)
        for i in new {
            let id = observed[i].id
            guard let label = labels[id], let item = staged.tiles.first(where: { $0.id == id }),
                let target = matchRule(
                    profile, model: staged, tile: item, label: label, screens: screens,
                    startup: needsStartup)
            else { continue }
            if let page = target.page { observed[i].route = page }
            if let floating = target.floating {
                observed[i].floating = floating
                observed[i].ruled = true
            }
        }
    }

    func matchRule(
        _ profile: AeroProfile, model: Engine, tile: Tile, label: WindowLabel, screens: [Display], startup: Bool
    )
        -> AeroProfile.Decision?
    {
        let owner = model.screens.first { $0.page == tile.page }?.id ?? model.desks[Int(tile.page) - 1].owner
        let monitor = screens.first { $0.id == owner }
        let app = label.pid > 0 ? NSRunningApplication(processIdentifier: label.pid) : nil
        return profile.match([
            "app-name": label.name, "app-bundle-id": label.bundleID, "app-pid": String(label.pid),
            "app-bundle-path": app?.bundleURL?.path ?? "", "app-exec-path": app?.executableURL?.path ?? "",
            "window-id": String(tile.id), "workspace": model.key(tile.page),
            "workspace-is-visible": String(model.visiblePages.contains(tile.page)),
            "workspace-is-focused": String(model.page == tile.page),
            "monitor-name": monitor?.name ?? "", "monitor-is-main": String(owner == screens.first?.id),
            "monitor-id": String((model.screens.firstIndex { $0.id == owner } ?? 0) + 1),
            "during-aerospace-startup": String(startup),
        ])
    }
}
