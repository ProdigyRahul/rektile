import Foundation
import RektileBlood

struct PlacementSpec: Codable, Sendable, Equatable {
    enum Anchor: String, Codable, Sendable, CaseIterable {
        case topLeft = "top-left"
        case top
        case topRight = "top-right"
        case left
        case center
        case right
        case bottomLeft = "bottom-left"
        case bottom
        case bottomRight = "bottom-right"

        var label: String { rawValue.replacingOccurrences(of: "-", with: " ").capitalized }
    }
    var anchor: Anchor = .center
    var width = "65%"
    var height = "80%"
    var x = "0"
    var y = "0"

    var arguments: String { [anchor.rawValue, width, height, x, y].joined(separator: " ") }

    func frame(in area: Frame, original: Frame) -> Frame? {
        let bytes = Array(arguments.utf8)
        var box = area
        var old = original
        var frame = Frame()
        guard rt_custom_frame(&box, &old, bytes, bytes.count, &frame), blood_last_trap_code() == 0
        else { return nil }
        return frame
    }

    static func capture(area: Frame, frame: Frame) throws -> Self {
        var box = area
        var actual = frame
        var buffer = [UInt8](repeating: 0, count: 128)
        let n = rt_capture_frame(&box, &actual, &buffer, 128)
        guard n > 0, n <= 128, blood_last_trap_code() == 0,
            let spec = parse(buffer: buffer, count: n)
        else { throw EngineError.invalidState }
        return spec
    }

    static func duplicate(_ command: String) -> Self? {
        guard command.hasPrefix("snap ") else { return nil }
        let bytes = Array(command.dropFirst(5).utf8)
        var buffer = [UInt8](repeating: 0, count: 128)
        let n = rt_duplicate_placement(bytes, bytes.count, &buffer, 128)
        guard n > 0, n <= 128, blood_last_trap_code() == 0 else { return nil }
        return parse(buffer: buffer, count: n)
    }

    private static func parse(buffer: [UInt8], count: UInt64) -> Self? {
        let parts = String(decoding: buffer.prefix(Int(count)), as: UTF8.self).split(separator: " ").map(
            String.init)
        guard parts.count == 5, let anchor = Anchor(rawValue: parts[0]) else { return nil }
        return Self(anchor: anchor, width: parts[1], height: parts[2], x: parts[3], y: parts[4])
    }
}

struct PlanEntry: Codable, Sendable, Equatable {
    var bundle = ""
    var number = 1
    var display = 0
    var placement = PlacementSpec()
}

struct WindowPlan: Codable, Identifiable, Sendable, Equatable {
    var id = UUID()
    var name = ""
    var targets = [PlanEntry()]
    var command: String { "window-plan " + id.uuidString }

    func copy() -> Self {
        var copy = self
        copy.id = UUID()
        copy.name += " copy"
        return copy
    }

    struct Window: Encodable {
        let id: UInt64
        let bundle: String
        let display: UInt64
    }
    private struct Request: Encodable {
        let plan: WindowPlan
        let selected: UInt64
        let displays: [UInt64]
        let windows: [Window]
    }

    func actions(in model: Engine, labels: [UInt64: WindowLabel]) throws -> [String] {
        let screens = Dictionary(uniqueKeysWithValues: model.screens.map { ($0.page, $0.id) })
        let available: [Window] = model.tiles.sorted { $0.id < $1.id }.compactMap { tile in
            guard !tile.sleeping, !tile.state.concealed, let display = screens[tile.page] else { return nil }
            return Window(id: tile.id, bundle: labels[tile.id]?.bundleID ?? "", display: display)
        }
        let request = Request(
            plan: self, selected: model.selected, displays: model.screensFromLeft.map(\.id), windows: available)
        let bytes = Array(try JSONEncoder().encode(request))
        return try EngineReader.call(
            capacity: 65_536, failure: EngineError.capacity,
            { rt_window_plan(bytes, bytes.count, $0, $1) }, read: { try $0.strings() })
    }
}

extension Engine {
    /// Saved layouts count displays from the left. The order of `screens`
    /// depends on the keymap.
    var screensFromLeft: [WorkArea] {
        screens.sorted { ($0.area.x, $0.area.y) < ($1.area.x, $1.area.y) }
    }
}

extension Controller {
    var savedPlans: [WindowPlan] { input.plans ?? [] }

    func captureLayout(name: String) throws -> WindowPlan {
        var positions: [String: Int] = [:]
        var entries: [PlanEntry] = []
        let screens = engine.screensFromLeft
        for tile in engine.tiles.sorted(by: { $0.id < $1.id }) where !tile.sleeping && !tile.state.concealed {
            guard let app = labels[tile.id], !app.bundleID.isEmpty,
                let screen = screens.firstIndex(where: { $0.page == tile.page })
            else { continue }
            positions[app.bundleID, default: 0] += 1
            let spec = try PlacementSpec.capture(area: screens[screen].area, frame: tile.frame)
            entries.append(
                PlanEntry(
                    bundle: app.bundleID, number: positions[app.bundleID] ?? 1,
                    display: screen + 1, placement: spec))
        }
        guard !entries.isEmpty else { throw SettingsError("Open at least one app window to save a layout.") }
        return WindowPlan(name: name, targets: entries)
    }

    func savePlan(_ plan: WindowPlan) throws {
        var all = savedPlans
        if let i = all.firstIndex(where: { $0.id == plan.id }) { all[i] = plan } else { all.append(plan) }
        try changeSnapping { $0.plans = all }
    }

    func removePlan(_ plan: WindowPlan) throws {
        try changeSnapping { profile in
            profile.plans?.removeAll { $0.id == plan.id }
            if var options = profile.snap {
                for preset in Array(options.bindings.keys) {
                    options.bindings[preset]?.removeAll { $0.command == plan.command }
                }
                profile.snap = options
            }
        }
    }

    /// Apps in a layout that have no window, on any workspace.
    func absentApps(in plan: WindowPlan) -> [String] {
        let present = Set(engine.tiles.filter { !$0.sleeping }.compactMap { labels[$0.id]?.bundleID })
        var absent: [String] = []
        for bundle in plan.targets.map(\.bundle)
        where !bundle.isEmpty && !present.contains(bundle) && !absent.contains(bundle) { absent.append(bundle) }
        return absent
    }

    /// `opens` is false for links. Those come from outside of Rektile.
    func applyPlan(_ plan: WindowPlan, activate: Bool, opens: Bool = true) throws {
        guard !busy && (isPreview || isLive) else { throw EngineError.unavailable }
        planTask?.cancel()
        let absent = opens && isLive ? absentApps(in: plan) : []
        if !absent.isEmpty, let open = desktop.open {
            openApps(absent, for: plan, activate: activate, with: open)
            return
        }
        let original = engine
        let actions = try plan.actions(in: original, labels: labels)
        var staged = original
        for command in actions { try staged.execute(command) }
        if original.selected != 0 && original.selected != staged.selected {
            try staged.execute("raise " + String(original.selected))
        }
        engine = staged
        history.record(original, .title(plan.name))
        revision &+= 1
        if isLive { apply(focus: activate) }
        rememberSoon()
        onChange?()
    }

    private func openApps(
        _ bundles: [String], for plan: WindowPlan, activate: Bool,
        with open: @escaping (String) async throws -> Void
    ) {
        notify("Opening \(bundles.map(InstalledApplication.name).formatted(.list(type: .and)))…")
        planTask = Task { [weak self] in
            for bundle in bundles {
                do { try await open(bundle) } catch {
                    self?.notify("\(InstalledApplication.name(of: bundle)) couldn’t be opened.")
                    return
                }
            }
            // An app may take seconds to start, and then open its windows
            // one after another.
            var settled = 0
            for _ in 0..<60 where settled < 10 {
                try? await Task.sleep(for: .milliseconds(200))
                guard let self, !Task.isCancelled, self.isLive else { return }
                if (try? plan.actions(in: self.engine, labels: self.labels)) != nil { break }
                settled = self.absentApps(in: plan).isEmpty ? settled + 1 : 0
            }
            guard let self, !Task.isCancelled, self.isLive else { return }
            self.planTask = nil
            do { try self.applyPlan(plan, activate: activate, opens: false) } catch {
                self.notify(error.localizedDescription)
            }
        }
    }

    func applyPlan(named name: String, activate: Bool, opens: Bool = true) throws {
        guard let plan = savedPlans.first(where: { $0.id.uuidString == name || $0.name == name })
        else { throw SettingsError("No layout or placement has that name.") }
        try applyPlan(plan, activate: activate, opens: opens)
    }
}
