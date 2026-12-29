import AppKit
import Observation
import SwiftUI

/// Earlier arrangements as small pictures, the current one and those that
/// undo left behind.
@MainActor @Observable
final class TimelineModel {
    struct Moment: Identifiable, Equatable {
        let id: Int
        let title: String
        let date: Date
        let desk: OverviewModel.Desk
    }

    let moments: [Moment]
    /// The arrangement on the screen.
    let current: Int
    /// How many fit side by side.
    let visible: Int
    private(set) var selection: Int
    private var first = 0

    init(_ controller: Controller, width: CGFloat) {
        let engine = controller.engine
        let (steps, index) = controller.history.steps(around: engine)
        moments = steps.enumerated().map { offset, step in
            // Show what would come back, without the windows that are gone.
            let state = offset == index ? engine : (try? step.engine.adopting(windowsOf: engine)) ?? step.engine
            return Moment(
                id: offset, title: controller.title(of: step.change), date: step.date,
                desk: OverviewModel.Desk(state.page, in: state, of: controller))
        }
        current = index
        selection = index
        visible = max(1, min(6, steps.count, Int((width - 60) / (Timeline.card + Timeline.gap))))
        select(index)
    }

    var shown: Range<Int> { first..<first + visible }

    func move(_ step: Int) { select(min(max(0, selection + step), moments.count - 1)) }

    /// Slides only as far as it takes to show one more on either side.
    func select(_ id: Int) {
        selection = id
        first = min(first, max(0, id - 1))
        first = max(first, min(id + 2, moments.count) - visible)
    }

    /// The command that leads from the current arrangement to the selected one.
    var command: String? {
        let steps = selection - current
        return steps == 0 ? nil : steps < 0 ? "undo \(-steps)" : "redo \(steps)"
    }
}

struct Timeline: View {
    let model: TimelineModel
    let choose: (Int) -> Void

    static let card: CGFloat = 176
    static let gap: CGFloat = 14

    var body: some View {
        HStack(alignment: .top, spacing: Self.gap) {
            ForEach(model.moments[model.shown]) { moment in
                card(moment).onTapGesture { choose(moment.id) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(name(moment)), \(time(moment))")
                    .accessibilityAddTraits(
                        moment.id == model.selection ? [.isButton, .isSelected] : .isButton
                    )
                    .accessibilityAction { choose(moment.id) }
            }
        }
        .padding(20)
        .font(.system(size: 12.5)).foregroundStyle(Ink.text)
        .background(Ink.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .fixedSize()
    }

    private func name(_ moment: TimelineModel.Moment) -> String {
        moment.id == model.current ? "Now" : moment.title
    }

    private func time(_ moment: TimelineModel.Moment) -> String {
        moment.date.formatted(date: .omitted, time: .shortened)
    }

    private func card(_ moment: TimelineModel.Moment) -> some View {
        let desk = moment.desk
        let size = CGSize(width: Self.card, height: 110)
        let selected = moment.id == model.selection
        return VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .topLeading) {
                Wallpaper(style: .soft)
                ForEach(desk.windows) { window in
                    let frame = desk.map(window.frame, to: size)
                    MapTile(
                        label: window.label, frame: frame, canvas: size, selected: false,
                        floating: window.floating, isTarget: false, zoomed: false, tabbed: window.tabs.count > 1
                    )
                    .frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY)
                    .zIndex(window.id == desk.focused ? 2 : (window.floating ? 1 : 0))
                }
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(selected ? Ink.mark : .clear, lineWidth: 2).padding(-4)
            }
            HStack(spacing: 8) {
                Text(name(moment)).fontWeight(selected ? .semibold : .regular)
                Spacer(minLength: 0)
                if moment.id != model.current {
                    Text(time(moment)).monospacedDigit().foregroundStyle(Ink.muted)
                }
            }
            .lineLimit(1).padding(.horizontal, 2)
        }
        .frame(width: size.width)
        .contentShape(Rectangle())
    }
}

/// Opens while the undo key is held. Letting go brings back the arrangement
/// that is selected. Opened without a key, it waits for Return or a click.
@MainActor
final class TimelinePanel: TransientPanel {
    let model: TimelineModel
    private weak var controller: Controller?
    private let modifiers: NSEvent.ModifierFlags
    private let pressed: () -> NSEvent.ModifierFlags
    private var watching: Task<Void, Never>?

    init(
        controller: Controller, modifiers: NSEvent.ModifierFlags, width: CGFloat? = nil,
        pressed: @escaping () -> NSEvent.ModifierFlags = { NSEvent.modifierFlags }
    ) {
        let area = controller.currentScreen?.visibleFrame
        model = TimelineModel(controller, width: width ?? area?.width ?? 1280)
        self.controller = controller
        // Shift goes forward, so letting go of it chooses nothing.
        let held = modifiers.subtracting(.shift)
        self.modifiers = held.isEmpty ? modifiers : held
        self.pressed = pressed
        super.init(title: "Arrangement history", size: CGSize(width: 600, height: 180))
        hasShadow = true
        let view = NSHostingView(rootView: Timeline(model: model) { [weak self] in self?.choose($0) })
        contentView = view
        setContentSize(view.fittingSize)
        if let area {
            setFrameOrigin(
                CGPoint(
                    x: (area.midX - frame.width / 2).rounded(), y: (area.midY - frame.height / 2).rounded()))
        }
    }

    private var released: Bool { !modifiers.isEmpty && pressed().isDisjoint(with: modifiers) }

    func present() {
        guard !released else { return orderOut(nil) }
        controller?.stepTimeline = { [weak self] step in
            guard let self, self.isVisible else { return false }
            self.model.move(step)
            return true
        }
        makeKeyAndOrderFront(nil)
        guard !modifiers.isEmpty else { return }
        // The release can come before this panel receives the keyboard.
        watching = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(40))
                guard let self, self.isVisible else { return }
                if self.released { return self.choose(self.model.selection) }
            }
        }
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .flagsChanged, !modifiers.isEmpty, event.modifierFlags.isDisjoint(with: modifiers) {
            return choose(model.selection)
        }
        if event.type == .keyDown, handle(event) { return }
        super.sendEvent(event)
    }

    override func handle(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 36, 76, 49: choose(model.selection)
        case 53: orderOut(nil)
        case 123: model.move(-1)
        case 124: model.move(1)
        default: return false
        }
        return true
    }

    override func orderOut(_ sender: Any?) {
        watching?.cancel()
        controller?.stepTimeline = nil
        super.orderOut(sender)
    }

    private func choose(_ id: Int) {
        guard controller?.stepTimeline != nil else { return }
        model.select(id)
        let command = model.command
        orderOut(nil)
        if let command { controller?.perform(command, activate: true) }
    }
}

extension Controller {
    /// Undo itself never waits. Its key shows the timeline when it stays down.
    func awaitTimeline(_ binding: Shortcut) {
        guard binding.then.isEmpty, binding.command == "undo" || binding.command == "redo" else { return }
        timelineTask?.cancel()
        timelineTask = Task { [weak self] in
            try? await Task.sleep(for: Peek.shortest)
            guard let self, !Task.isCancelled, self.isLive else { return }
            self.onTimeline?(Chord.modifiers(of: binding.keys))
        }
    }

    /// While the timeline is open, the same keys move along it.
    func followsTimeline(_ binding: Shortcut) -> Bool {
        switch binding.command {
        case "undo": stepTimeline?(-1) == true
        case "redo": stepTimeline?(1) == true
        default: false
        }
    }
}
