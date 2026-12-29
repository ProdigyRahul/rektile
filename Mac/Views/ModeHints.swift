import AppKit
import SwiftUI

/// The keys of a mode, such as the service mode of AeroSpace.
struct ModeHint: View {
    struct Key: Identifiable, Equatable {
        let id: String
        let title: String
    }

    let name: String
    let keys: [Key]
    static let limit = 24

    @MainActor init(_ owner: Controller) {
        name = owner.bindingMode.capitalized
        var known: Set<String> = []
        keys = owner.currentShortcuts.filter {
            $0.keys != "off" && !owner.conflicts.contains($0.title) && known.insert($0.keys).inserted
        }.map {
            // A command of the user's own can be long.
            Key(id: $0.keys, title: $0.title.count > 40 ? $0.title.prefix(39) + "…" : $0.title)
        }
    }

    var body: some View {
        let shown = keys.prefix(Self.limit)
        let rows = max(6, (shown.count + 1) / 2)
        VStack(alignment: .leading, spacing: 14) {
            Text(name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
            HStack(alignment: .top, spacing: 32) {
                ForEach(Array(stride(from: 0, to: shown.count, by: rows)), id: \.self) { start in
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                        ForEach(shown[start..<min(start + rows, shown.count)]) { key in
                            GridRow {
                                Keycaps(keys: key.id)
                                Text(key.title).font(.system(size: 13)).fixedSize()
                            }
                        }
                    }
                }
            }
            if keys.count > shown.count {
                Text("\(keys.count - shown.count) more in Shortcuts").font(.system(size: 12))
                    .foregroundStyle(Ink.muted)
            }
        }
        .padding(20)
        .foregroundStyle(Ink.text)
        .background(Ink.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .fixedSize()
    }
}

/// Shows them to anyone who pauses in a mode. The panel takes no clicks, keys
/// or focus, and leaves with the mode.
@MainActor
final class ModeHints {
    static let delay: Duration = .milliseconds(400)

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    private(set) var panel: NSPanel?
    private var showing: Task<Void, Never>?

    func update(_ owner: Controller, after delay: Duration = delay) {
        stop()
        guard owner.bindingMode != "main", owner.isLive, owner.input.hidesModeKeys != true else { return }
        showing = Task { [weak self, weak owner] in
            try? await Task.sleep(for: delay)
            guard let self, let owner, !Task.isCancelled else { return }
            self.show(owner)
        }
    }

    func show(_ owner: Controller) {
        let view = NSHostingView(rootView: ModeHint(owner))
        view.sizingOptions = [.intrinsicContentSize]
        let panel = Panel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Keys of this mode"
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentView = view
        let size = view.fittingSize
        let area = owner.currentScreen?.visibleFrame ?? .zero
        panel.setFrame(
            CGRect(
                x: (area.midX - size.width / 2).rounded(), y: (area.minY + area.height * 0.08).rounded(),
                width: size.width, height: size.height), display: true)
        self.panel = panel
        panel.orderFrontRegardless()
    }

    func stop() {
        showing?.cancel()
        showing = nil
        panel?.orderOut(nil)
        panel = nil
    }
}
