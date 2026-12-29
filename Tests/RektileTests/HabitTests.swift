import AppKit
import Testing

@testable import Rektile

@MainActor
struct HabitTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let area = PreviewDesktop.display.workArea

    private func controller() throws -> Controller {
        try Controller(store: SettingsStore(directory: folder), support: folder, desktop: DesktopSource())
    }

    /// Opens a window, runs a command on it and looks again when it has settled.
    private func open(
        _ id: UInt64, in app: Controller, then command: String?, closes: Bool = false, floats: Bool = false
    ) throws {
        let name = "com.apple.Notes"
        let window = ObservedWindow(
            id: id, frame: Frame(x: 100, y: 100, w: 500, h: 400), route: 0, app: 77, floating: floats,
            sleeping: false, opened: true, ruled: false, min_width: 0, min_height: 0)
        let old = app.engine
        let others = old.tiles.map { tile in
            ObservedWindow(
                id: tile.id, frame: tile.frame, route: 0, app: tile.app, floating: tile.floating,
                sleeping: tile.sleeping, opened: tile.id > 900, ruled: false, min_width: 0, min_height: 0)
        }
        try app.engine.observe(others + [window], areas: [area], active: id)
        app.labels[id] = WindowLabel(id: id, name: "Notes", bundleID: name, pid: 0)
        let start = ContinuousClock.now
        app.learnHabits(since: old, seen: others + [window], now: start)
        if let command { try app.engine.execute(command) }
        app.learnHabits(since: app.engine, seen: others + [window], now: start + .seconds(5))
        let prior = app.engine
        if closes { try app.engine.observe(others, areas: [area]) }
        let later: Duration = closes ? .seconds(9) : .seconds(121)
        app.learnHabits(since: prior, seen: closes ? others : others + [window], now: start + later)
    }

    @Test func theThirdTimeOffersARule() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try controller()
        var asked: [AppRule] = []
        app.onSuggestRule = { asked.append($0) }
        try open(901, in: app, then: "float")
        try open(902, in: app, then: "float")
        // A window that is closed again at once does not count against it.
        try open(903, in: app, then: nil, closes: true)
        #expect(app.suggestedRules.isEmpty && asked.isEmpty)
        try open(904, in: app, then: "float")
        #expect(asked == [AppRule(bundleID: "com.apple.Notes", behavior: .float, workspace: nil)])
        #expect(app.suggestedRules == asked && app.question(for: asked[0]) == "Always float Notes?")
        // It asks once, and the rules page keeps the question.
        try open(905, in: app, then: "float")
        #expect(asked.count == 1 && app.suggestedRules.count == 1)

        await app.habitsTask?.value
        let saved = try String(contentsOf: folder.appendingPathComponent("habits.json"), encoding: .utf8)
        #expect(saved.contains("com.apple.Notes") && !saved.contains("905"))
        #expect(try controller().suggestedRules == asked, "It survives a restart")

        app.acceptRule(asked[0])
        await app.habitsTask?.value
        #expect(app.config.rules == asked && app.suggestedRules.isEmpty && app.habits == Habits())
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("habits.json").path))
        // The rule decides from now on.
        try open(906, in: app, then: "float")
        #expect(app.habits == Habits())
    }

    @Test func noMeansNoForThatHabitOnly() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try controller()
        var asked: [AppRule] = []
        app.onSuggestRule = { asked.append($0) }
        for id in 901...903 { try open(UInt64(id), in: app, then: "move-node-to-workspace 3") }
        #expect(asked == [AppRule(bundleID: "com.apple.Notes", behavior: .tile, workspace: 3)])
        #expect(app.question(for: asked[0]) == "Always open Notes on Workspace 3?")
        app.declineRule(asked[0])
        for id in 904...907 { try open(UInt64(id), in: app, then: "move-node-to-workspace 3") }
        #expect(asked.count == 1 && app.suggestedRules.isEmpty)
        for id in 908...910 { try open(UInt64(id), in: app, then: "move-node-to-workspace 4") }
        #expect(asked.map(\.workspace) == [3, 4])

        try app.setSuggestsRules(false)
        await app.habitsTask?.value
        #expect(app.suggestedRules.isEmpty && app.habits == Habits())
        for id in 911...914 { try open(UInt64(id), in: app, then: "float") }
        #expect(asked.count == 2 && app.arrivals.isEmpty)
    }

    @Test func onlyARuleThatWorksIsSuggested() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try controller()
        // These float by themselves, whatever a rule says.
        for id in 901...904 { try open(UInt64(id), in: app, then: "float", floats: true) }
        #expect(app.suggestedRules.isEmpty && app.habits == Habits())
        app.engine.policy.float_new = true
        for id in 911...913 { try open(UInt64(id), in: app, then: "float") }
        #expect(app.suggestedRules.map(\.behavior) == [.tile])
    }

    @Test func theQuestionNeverTakesTheKeyboardAndLeaves() async throws {
        let app = try Controller(persistent: false)
        let question = RuleSuggestion(alpha: 0)
        question.show(
            AppRule(bundleID: "com.apple.Notes", behavior: .float, workspace: nil), for: app,
            time: .milliseconds(60))
        let panel = try #require(question.panel)
        #expect(!panel.canBecomeKey && !panel.canBecomeMain && !panel.ignoresMouseEvents)
        let area = try #require(app.currentScreen?.visibleFrame)
        #expect(area.contains(panel.frame) && panel.frame.height == 52)
        for _ in 0..<40 where question.panel != nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(question.panel == nil)
    }
}

/// These run with the other real windows, in `make test-ax`.
extension AccessibilityTests {
    @Test @MainActor func aNewWindowThatIsFloatedCountsOnce() async throws {
        let session = try await Session()
        let app = session.app
        #expect(app.arrivals.isEmpty, "The windows that were there already do not count")
        try session.send("+")
        #expect(try await session.eventually { app.engine.tiles.count == 4 })
        await app.writeTask?.value
        let id = try #require(app.arrivals.keys.first)
        #expect(app.arrivals.count == 1 && app.engine.tiles.contains { $0.id == id && !$0.floating })
        try app.dispatch("raise \(id)", activate: false)
        try app.dispatch("float", activate: false)
        await app.writeTask?.value
        app.learnHabits(since: app.engine, seen: app.lastSeen, now: .now + Controller.settling)
        let onceAndFloating: UInt32 = 1 | 4
        #expect(app.arrivals.isEmpty && app.habits.apps.count == 1)
        #expect(app.habits.apps.first?.value == onceAndFloating)
        await session.end()
    }
}
