import AppKit
import Testing

@testable import Rektile

@MainActor
struct DropZoneTests {
    private let external = Display(
        id: 16, name: "Secondary", bounds: CGRect(x: -1440, y: -100, width: 1440, height: 900),
        usable: CGRect(x: -1440, y: -76, width: 1440, height: 876))

    private func controller(zones: String?, plans: [WindowPlan]? = nil) throws -> Controller {
        let app = try Controller(persistent: false)
        app.displays = [PreviewDesktop.display, external]
        app.engine.assign(app.displays, pins: [])
        let seen = app.engine.tiles.map { tile in
            ObservedWindow(
                id: tile.id, frame: tile.frame, route: 0, app: tile.app, floating: tile.floating,
                sleeping: tile.sleeping, min_width: 0, min_height: 0)
        }
        try app.engine.observe(seen, areas: app.displays.map(\.workArea), active: app.engine.selected)
        try app.changeSnapping {
            $0.plans = plans
            var snap = $0.snapping
            snap.zones = zones
            $0.snap = snap
        }
        return app
    }

    @Test(arguments: [("thirds", 3), ("center", 3), ("quarters", 4)])
    func everySetFillsTheDisplayAndADropLandsInItsZone(_ name: String, _ count: Int) throws {
        let app = try controller(zones: name)
        #expect(DropZone.sets.contains { $0.name == name && $0.actions.count == count })
        for display in app.displays {
            let zones = app.dropZones(on: display.id)
            #expect(zones.count == count)
            let area = zones.map { $0.frame.width * $0.frame.height }.reduce(0, +)
            let whole = display.usable.width * display.usable.height
            #expect(area > whole * 0.9 && area <= whole)
            for zone in zones {
                let center = CGPoint(x: zone.frame.midX, y: zone.frame.midY)
                #expect(DropZone.under(center, in: zones) == zone)
                let after = try DropTarget.zone(zone).plan(app.engine, for: app.engine.selected, catalog: [])
                #expect(after.selectedTile?.frame.rect == zone.frame && after.currentScreen?.id == display.id)
            }
        }
    }

    @Test func aSavedLayoutGivesItsPlacesAsZones() throws {
        var plan = WindowPlan(name: "Desk")
        plan.targets = [
            PlanEntry(bundle: "c", placement: PlacementSpec(anchor: .left, width: "70%", height: "100%")),
            PlanEntry(bundle: "a", placement: PlacementSpec(anchor: .right, width: "30%", height: "100%")),
            PlanEntry(bundle: "b", placement: PlacementSpec(anchor: .right, width: "30%", height: "100%")),
        ]
        let app = try controller(zones: plan.id.uuidString, plans: [plan])
        // Two windows of the layout share a place, and it also fits the other display.
        for display in app.displays {
            let zones = app.dropZones(on: display.id)
            #expect(zones.count == 2 && zones[0].frame.width > zones[1].frame.width)
            #expect(zones.allSatisfy { display.usable.contains($0.frame) })
        }
        try app.changeSnapping { $0.plans = nil }
        #expect(app.dropZones(on: 1).isEmpty, "The layout was deleted")
    }

    @Test func shiftShowsTheZonesAndAReleaseUsesTheMarkedOne() throws {
        let app = try controller(zones: "thirds")
        let edges = EdgeSnapping(alpha: 0)
        let zones = app.dropZones(on: 1)
        let point = CGPoint(x: zones[2].frame.midX, y: zones[2].frame.midY)
        edges.update(app, at: point, shift: false)
        #expect(edges.target == nil && !edges.overlay.isVisible)
        edges.update(app, at: point, shift: true)
        #expect(edges.target == .zone(zones[2]) && edges.overlay.isVisible && edges.overlay.frames.count == 3)
        #expect(edges.drop(at: point, on: app) == .zone(zones[2]))
        // The other display has zones of its own.
        edges.update(app, at: CGPoint(x: -1400, y: 300), shift: true)
        #expect(edges.target == .zone(app.dropZones(on: 16)[0]))
        edges.update(app, at: point, shift: false)
        #expect(edges.target == nil && !edges.overlay.isVisible && edges.drop(at: point, on: app) == nil)

        // Dragging a border shows no zones.
        edges.report(resized: true)
        edges.update(app, at: point, shift: true)
        #expect(edges.target == nil && !edges.overlay.isVisible && edges.drop(at: point, on: app) == nil)
        edges.stop()

        // The edges of the screen still work without ⇧.
        try app.changeSnapping { $0.snapEdges = true }
        let corner = CGPoint(x: 2, y: 2)
        edges.update(app, at: corner, shift: false)
        guard case .edge = edges.target else {
            Issue.record("Expected the corner")
            return
        }
        edges.update(app, at: corner, shift: true)
        guard case .edge = edges.target else { return edges.stop() }
        Issue.record("⇧ asks for a zone")
    }

    @Test func movesNextToAChangeOfSizeBelongToADraggedBorder() {
        let edges = EdgeSnapping(alpha: 0)
        let start = ContinuousClock.now
        edges.report(resized: false, at: start)
        #expect(!edges.isResizing)
        for step in 1...20 {
            edges.report(resized: true, at: start + .milliseconds(step * 100))
            edges.report(resized: false, at: start + .milliseconds(step * 100 + 5))
            #expect(edges.isResizing)
        }
        // A window that changed its size once as it was dragged off.
        edges.report(resized: false, at: start + .milliseconds(2200))
        #expect(edges.isResizing)
        edges.report(resized: false, at: start + .milliseconds(2400))
        #expect(!edges.isResizing)
        edges.report(resized: true, at: start + .milliseconds(2500))
        edges.stop()
        #expect(!edges.isResizing, "The next drag starts anew")
    }

    @Test func zonesAreOffUntilChosenAndKeptInTheSettings() throws {
        let app = try controller(zones: nil)
        let edges = EdgeSnapping(alpha: 0)
        edges.update(app, at: CGPoint(x: 400, y: 400), shift: true)
        #expect(edges.target == nil && !edges.overlay.isVisible && app.dropZones(on: 1).isEmpty)
        var snap = SnapPreferences()
        snap.zones = "center"
        let data = try JSONEncoder().encode(snap)
        #expect(try JSONDecoder().decode(SnapPreferences.self, from: data).zones == "center")
        snap.zones = String(repeating: "x", count: 65)
        #expect(throws: (any Error).self) { try snap.validate() }
    }
}
