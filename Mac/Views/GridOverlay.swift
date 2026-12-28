import AppKit
import Observation
import SwiftUI

@MainActor @Observable
final class GridSelection {
    struct Cell: Equatable {
        var x: Int
        var y: Int
    }
    let window: UInt64
    let page: UInt64
    let screen: UInt64
    let focusRevision: UInt64
    let preview: Bool
    var columns = 6
    var rows = 4
    private(set) var anchor = Cell(x: 0, y: 0)
    private(set) var cursor = Cell(x: 2, y: 3)
    private let original: Engine

    init(_ controller: Controller) throws {
        let engine = controller.engine
        guard engine.selected != 0, let id = engine.currentScreen?.id else { throw EngineError.unavailable }
        window = engine.selected
        page = engine.page
        screen = id
        original = engine
        focusRevision = controller.focusRevision
        preview = controller.isPreview
    }

    var start: Cell { Cell(x: min(anchor.x, cursor.x), y: min(anchor.y, cursor.y)) }
    var width: Int { abs(anchor.x - cursor.x) + 1 }
    var height: Int { abs(anchor.y - cursor.y) + 1 }
    var command: String {
        "snap grid \(start.x) \(start.y) \(width) \(height) \(columns) \(rows) --window-id \(window)"
    }
    var dimensions: String {
        var temp = original
        guard (try? temp.execute(command)) != nil, let frame = temp.selectedTile?.frame else { return "" }
        return "\(frame.w) × \(frame.h) pt"
    }

    func stillTargets(_ manager: Controller) -> Bool {
        let model = manager.engine
        return manager.focusRevision == focusRevision && manager.isPreview == preview
            && model.selected == window && model.page == page && model.currentScreen?.id == screen
            && model.currentScreen?.area.rect == original.currentScreen?.area.rect
    }

    func move(dx: Int, dy: Int, extending: Bool) {
        if extending {
            cursor.x = max(0, min(columns - 1, cursor.x + dx))
            cursor.y = max(0, min(rows - 1, cursor.y + dy))
        } else {
            let x = max(-start.x, min(columns - start.x - width, dx))
            let y = max(-start.y, min(rows - start.y - height, dy))
            anchor.x += x
            anchor.y += y
            cursor.x += x
            cursor.y += y
        }
    }

    func adjust(columns delta: Int, rows rowDelta: Int) {
        columns = min(16, max(1, columns + delta))
        rows = min(16, max(1, rows + rowDelta))
        anchor.x = min(anchor.x, columns - 1)
        anchor.y = min(anchor.y, rows - 1)
        cursor.x = min(cursor.x, columns - 1)
        cursor.y = min(cursor.y, rows - 1)
    }

    func drag(from origin: CGPoint, to end: CGPoint, in size: CGSize) {
        guard size.width > 0 && size.height > 0 else { return }
        func cell(_ point: CGPoint) -> Cell {
            Cell(
                x: min(columns - 1, max(0, Int(point.x * CGFloat(columns) / size.width))),
                y: min(rows - 1, max(0, Int(point.y * CGFloat(rows) / size.height))))
        }
        let first = cell(origin)
        let last = cell(end)
        if anchor != first { anchor = first }
        if cursor != last { cursor = last }
    }
}

struct GridOverlay: View {
    let selection: GridSelection
    let apply: () -> Void
    let cancel: () -> Void

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.28)
                Canvas { context, size in
                    let w = size.width / CGFloat(selection.columns)
                    let h = size.height / CGFloat(selection.rows)
                    for row in 0..<selection.rows {
                        for column in 0..<selection.columns {
                            let rect = CGRect(x: CGFloat(column) * w, y: CGFloat(row) * h, width: w, height: h)
                                .insetBy(dx: 3, dy: 3)
                            let tile = Path(roundedRect: rect, cornerRadius: 9)
                            context.fill(tile, with: .color(.black.opacity(0.2)))
                            context.stroke(tile, with: .color(.white.opacity(0.46)), lineWidth: 1)
                        }
                    }
                    let selected = CGRect(
                        x: CGFloat(selection.start.x) * w, y: CGFloat(selection.start.y) * h,
                        width: CGFloat(selection.width) * w, height: CGFloat(selection.height) * h
                    ).insetBy(dx: 3, dy: 3)
                    let region = Path(roundedRect: selected, cornerRadius: 10)
                    context.fill(region, with: .color(Ink.mark.opacity(0.36)))
                    context.stroke(region, with: .color(.white), lineWidth: 2.5)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { drag in
                        selection.drag(from: drag.startLocation, to: drag.location, in: proxy.size)
                    }.onEnded { drag in
                        selection.drag(from: drag.startLocation, to: drag.location, in: proxy.size)
                        apply()
                    }
                )
                .accessibilityLabel("Window placement grid")
                .accessibilityValue("\(selection.width) by \(selection.height) cells, \(selection.dimensions)")
                VStack {
                    Spacer()
                    HStack(spacing: 14) {
                        Text(selection.dimensions).monospacedDigit().fontWeight(.medium)
                        Divider().frame(height: 18)
                        Stepper(
                            "Columns \(selection.columns)",
                            onIncrement: { selection.adjust(columns: 1, rows: 0) },
                            onDecrement: { selection.adjust(columns: -1, rows: 0) }
                        ).fixedSize()
                        Stepper(
                            "Rows \(selection.rows)", onIncrement: { selection.adjust(columns: 0, rows: 1) },
                            onDecrement: { selection.adjust(columns: 0, rows: -1) }
                        ).fixedSize()
                        if proxy.size.width > 860 {
                            Text("Arrows move · Shift resizes").foregroundStyle(Ink.muted)
                        }
                        Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                        Button("Apply", action: apply).buttonStyle(PrimaryButton()).keyboardShortcut(
                            .defaultAction)
                    }
                    .font(.system(size: 13)).padding(.horizontal, 16).padding(.vertical, 10)
                    .foregroundStyle(Ink.text).background(Ink.surface, in: RoundedRectangle(cornerRadius: 14))
                    .shadow(color: .black.opacity(0.22), radius: 12, y: 5)
                    .padding(.bottom, 20)
                }
            }
        }
    }
}

@MainActor
final class GridPanel: NSPanel {
    private weak var controller: Controller?
    let selection: GridSelection
    var onDismiss: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(controller: Controller) throws {
        selection = try GridSelection(controller)
        self.controller = controller
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: 840, height: 500),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        level = .floating
        title = "Grid overlay"
        isOpaque = false
        backgroundColor = .clear
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        contentView = NSHostingView(
            rootView: GridOverlay(
                selection: selection,
                apply: { [weak self] in self?.commit() }, cancel: { [weak self] in self?.orderOut(nil) }))
    }

    func present() {
        if !selection.preview, let top = NSScreen.screens.first?.frame.maxY,
            let area = controller?.engine.currentScreen?.area.rect
        {
            setFrame(Display.accessibilityRect(area, primaryTop: top), display: true)
        } else {
            center()
        }
        makeKeyAndOrderFront(nil)
    }

    override func orderOut(_ sender: Any?) {
        let dismiss = onDismiss
        onDismiss = nil
        super.orderOut(sender)
        dismiss?()
    }

    override func resignKey() {
        super.resignKey()
        if isVisible { orderOut(nil) }
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && event.modifierFlags.intersection([.control, .command, .option]).isEmpty {
            let extend = event.modifierFlags.contains(.shift)
            switch event.keyCode {
            case 123: selection.move(dx: -1, dy: 0, extending: extend)
            case 124: selection.move(dx: 1, dy: 0, extending: extend)
            case 125: selection.move(dx: 0, dy: 1, extending: extend)
            case 126: selection.move(dx: 0, dy: -1, extending: extend)
            case 24, 27:
                let delta = event.keyCode == 24 ? 1 : -1
                selection.adjust(columns: extend ? 0 : delta, rows: extend ? delta : 0)
            case 36, 76: commit()
            case 53: orderOut(nil)
            default: super.sendEvent(event)
            }
            return
        }
        super.sendEvent(event)
    }

    private func commit() {
        orderOut(nil)
        guard let controller else { return }
        Task { [selection] in
            do { try await controller.applyGrid(selection) } catch {
                controller.notify(error.localizedDescription)
            }
        }
    }
}

extension Controller {
    func applyGrid(_ selection: GridSelection) async throws {
        let changed = SettingsError("The focused window changed. No windows were moved.")
        guard selection.stillTargets(self), isLive || isPreview else { throw changed }
        if isLive, desktop.controlsPointer, desktop.frontmost() != getpid() {
            guard let pid = labels[selection.window]?.pid, desktop.frontmost() == pid,
                await server.isFocused(selection.window), desktop.frontmost() == pid
            else { throw changed }
        }
        guard selection.stillTargets(self) else { throw changed }
        try dispatch(selection.command, activate: true)
    }
}
