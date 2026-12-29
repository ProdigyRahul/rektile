import AppKit
import RektileBlood

/// Corrections that come back with each new window of an app. This keeps the
/// app's identifier, what was done and how many times in a row, and nothing
/// about the windows or when it happened.
struct Habits: Codable, Equatable, Sendable {
    /// How a new window opened, until it is clear how it was left.
    struct Arrival {
        let bundleID: String
        let opened: UInt32
        /// It has a fixed size, for example, so no rule can tile it.
        let floatsAnyway: Bool
        let date: ContinuousClock.Instant
    }

    /// Two bits for the streak, one for floating, the rest for the workspace.
    static func code(page: UInt64, floating: Bool) -> UInt32 {
        UInt32(clamping: page) << 3 | (floating ? 4 : 0)
    }

    var version = 1
    var apps: [String: UInt32] = [:]
    /// The habits that nobody wanted a rule for.
    var declined: [String: UInt32] = [:]

    /// Returns whether this makes it a habit worth a rule.
    mutating func learn(_ bundleID: String, opened: UInt32, left: UInt32, closed: Bool) -> Bool {
        let before = apps[bundleID] ?? 0
        let after = rt_habit(before, opened, left, closed)
        guard blood_last_trap_code() == 0, after != before else { return false }
        apps[bundleID] = after & 3 == 0 ? nil : after
        return after & 3 == 3 && declined[bundleID] != after
    }

    func rule(for bundleID: String) -> AppRule? {
        guard let code = apps[bundleID], code & 3 == 3, declined[bundleID] != code else { return nil }
        return AppRule(
            bundleID: bundleID, behavior: code & 4 == 0 ? .tile : .float,
            workspace: code >> 3 == 0 ? nil : Int(code >> 3))
    }

    static func read(from url: URL) -> Habits? {
        guard let data = try? Data(contentsOf: url), data.count <= 262_144,
            let habits = try? JSONDecoder().decode(Habits.self, from: data), habits.version == 1
        else { return nil }
        return habits
    }

    func write(to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

extension Controller {
    /// A window that is still where it opened after this long was left there.
    static let settling: Duration = .seconds(120)

    var suggestsRules: Bool { input.suggestsRules != false && !input.keymap.manual }

    /// Rules for the corrections that keep coming back, by app.
    var suggestedRules: [AppRule] {
        guard suggestsRules else { return [] }
        return habits.apps.keys.sorted().compactMap { bundleID in
            config.rules.contains { $0.bundleID == bundleID } ? nil : habits.rule(for: bundleID)
        }
    }

    /// Looks at the windows that are new since `prior`, and at those that
    /// have been open long enough or are gone again.
    func learnHabits(since prior: Engine, seen: [ObservedWindow], now: ContinuousClock.Instant = .now) {
        guard suggestsRules else {
            arrivals = [:]
            return
        }
        for window in seen where window.opened && !window.ruled && !window.sleeping {
            guard !prior.tiles.contains(where: { $0.id == window.id }),
                let tile = engine.tiles.first(where: { $0.id == window.id }),
                let bundleID = labels[window.id]?.bundleID, !bundleID.isEmpty
            else { continue }
            arrivals[window.id] = .init(
                bundleID: bundleID, opened: Habits.code(page: tile.page, floating: tile.floating),
                floatsAnyway: window.floating, date: now)
        }
        for (id, arrival) in arrivals {
            let open = engine.tiles.first { $0.id == id }
            guard open == nil || now - arrival.date >= Self.settling else { continue }
            arrivals[id] = nil
            // A borrowed window is on its way back. A rule already decides for its app.
            guard let tile = open ?? prior.tiles.first(where: { $0.id == id }), tile.loan.page == 0,
                tile.floating || !arrival.floatsAnyway,
                !config.rules.contains(where: { $0.bundleID == arrival.bundleID })
            else { continue }
            let known = habits
            let formed = habits.learn(
                arrival.bundleID, opened: arrival.opened,
                left: Habits.code(page: tile.page, floating: tile.floating), closed: open == nil)
            if habits != known { saveHabits() }
            if formed, let rule = habits.rule(for: arrival.bundleID) { onSuggestRule?(rule) }
        }
    }

    func setSuggestsRules(_ enabled: Bool) throws {
        try changeSnapping { $0.suggestsRules = enabled ? nil : false }
        guard !enabled else { return }
        (habits, arrivals) = (Habits(), [:])
        saveHabits()
    }

    func acceptRule(_ rule: AppRule) {
        do {
            try editSettings { config in
                config.rules.removeAll { $0.bundleID == rule.bundleID }
                config.rules.append(rule)
            }
            habits.apps[rule.bundleID] = nil
            saveHabits()
        } catch { notify(error.localizedDescription) }
    }

    func declineRule(_ rule: AppRule) {
        habits.declined[rule.bundleID] = habits.apps.removeValue(forKey: rule.bundleID)
        saveHabits()
    }

    private func saveHabits() {
        guard persistent else { return }
        let (habits, url, last) = (habits, habitsURL, habitsTask)
        habitsTask = Task.detached(priority: .utility) {
            await last?.value
            if habits == Habits() {
                try? FileManager.default.removeItem(at: url)
            } else {
                try? habits.write(to: url)
            }
        }
    }

    /// “Always float Calculator?”
    func question(for rule: AppRule) -> String {
        let name = InstalledApplication.name(of: rule.bundleID)
        guard let number = rule.workspace else { return "Always \(rule.behavior.rawValue) \(name)?" }
        let place = number <= engine.names.count ? workspaceTitle(UInt64(number)) : "Workspace \(number)"
        return rule.behavior == .float
            ? "Always float \(name) on \(place)?" : "Always open \(name) on \(place)?"
    }
}
