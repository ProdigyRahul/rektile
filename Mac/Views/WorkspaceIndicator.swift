import AppKit
import SwiftUI

/// What the indicator says about a workspace. Window titles are never used.
struct WorkspaceSummary: Equatable {
    var name: String
    var apps: [WindowLabel] = []

    init(name: String, apps: [WindowLabel] = []) {
        self.name = name
        self.apps = apps
    }

    @MainActor init(_ page: UInt64, in owner: Controller) {
        name = owner.workspaceTitle(page)
        var seen: Set<String> = []
        for tile in owner.engine.tiles where tile.page == page && !tile.sleeping && tile.state.layer != 2 {
            guard let label = owner.labels[tile.id],
                seen.insert(label.bundleID.isEmpty ? String(label.pid) : label.bundleID).inserted
            else { continue }
            apps.append(label)
        }
    }
}

struct WorkspaceBadge: View {
    let summary: WorkspaceSummary

    var body: some View {
        // Count the rest once there is more than one app to count.
        let shown = summary.apps.count > 8 ? 7 : 8
        HStack(spacing: 14) {
            Text(summary.name).font(.system(size: 17, weight: .semibold))
                .lineLimit(1).truncationMode(.middle).frame(maxWidth: 300)
            if !summary.apps.isEmpty {
                HStack(spacing: 6) {
                    ForEach(summary.apps.prefix(shown)) { ApplicationIcon(label: $0, size: 26) }
                    if summary.apps.count > shown {
                        Text("+\(summary.apps.count - shown)").font(.system(size: 13)).monospacedDigit()
                            .foregroundStyle(Ink.muted)
                    }
                }
            }
        }
        .padding(.horizontal, 18).frame(height: 52)
        .foregroundStyle(Ink.text)
        .background(Ink.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .fixedSize()
    }
}

/// Names the workspace for a moment after a display changed to it. The panel
/// is only ever looked at: it takes no clicks, keys or focus.
@MainActor
final class WorkspaceIndicator {
    /// None of Rektile's other windows is at this level.
    nonisolated static let level = NSWindow.Level.statusBar

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    /// The name of the workspace each display showed at the last check.
    private var last: [UInt64: String]?
    private var panel: Panel?
    private var hiding: Task<Void, Never>?
    lazy var present: (WorkspaceSummary, Display) -> Void = { [weak self] in self?.show($0, on: $1) }

    /// The display that changed to another workspace. If two of them traded
    /// places, it is the one with the keyboard.
    static func changed(from last: [UInt64: String], to engine: Engine) -> WorkArea? {
        let changed = engine.screens.filter { screen in
            last[screen.id].map { $0 != engine.key(screen.page) } ?? false
        }
        return changed.first { $0.page == engine.page } ?? changed.first
    }

    /// Runs after windows were placed and focused, so it never holds them up.
    func update(_ owner: Controller) {
        let engine = owner.engine
        let previous = last
        last = Dictionary(
            engine.screens.map { ($0.id, engine.key($0.page)) }, uniquingKeysWith: { first, _ in first })
        guard owner.config.workspaceIndicator, let previous,
            let screen = Self.changed(from: previous, to: engine),
            let display = owner.displays.first(where: { $0.id == screen.id })
        else { return }
        present(WorkspaceSummary(screen.page, in: owner), display)
    }

    func stop() {
        last = nil
        hiding?.cancel()
        release()
    }

    private func release() {
        hiding = nil
        guard let panel else { return }
        panel.orderOut(nil)
        self.panel = nil
        WindowLabel.releaseIcons()
    }

    /// The same panel for every switch, filled in and placed low on the display.
    func prepare(_ summary: WorkspaceSummary, on display: Display, primaryTop: CGFloat) -> NSPanel {
        let panel = panel ?? makePanel()
        self.panel = panel
        let view: NSHostingView<WorkspaceBadge>
        if let current = panel.contentView as? NSHostingView<WorkspaceBadge> {
            view = current
            view.rootView = WorkspaceBadge(summary: summary)
        } else {
            view = NSHostingView(rootView: WorkspaceBadge(summary: summary))
            view.sizingOptions = [.intrinsicContentSize]
            panel.contentView = view
        }
        let size = view.fittingSize
        let area = Display.accessibilityRect(display.usable, primaryTop: primaryTop)
        panel.setFrame(
            CGRect(
                x: (area.midX - size.width / 2).rounded(), y: (area.minY + area.height * 0.12).rounded(),
                width: size.width, height: size.height), display: true)
        return panel
    }

    private func show(_ summary: WorkspaceSummary, on display: Display) {
        guard let top = NSScreen.screens.first?.frame.maxY else { return }
        hiding?.cancel()
        let panel = prepare(summary, on: display, primaryTop: top)
        // This also ends a fade that is still running.
        Self.fade(panel, to: 1, seconds: 0)
        panel.orderFrontRegardless()
        panel.invalidateShadow()
        hiding = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                Self.fade(panel, to: 0, seconds: 0.16)
                try? await Task.sleep(for: .milliseconds(160))
                guard !Task.isCancelled else { return }
            }
            panel.orderOut(nil)
            // More switches often follow. Do not keep the panel for hours.
            try? await Task.sleep(for: .seconds(30), tolerance: .seconds(10))
            if !Task.isCancelled { self?.release() }
        }
    }

    private static func fade(_ panel: NSPanel, to alpha: CGFloat, seconds: TimeInterval) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = seconds
            panel.animator().alphaValue = alpha
        }
    }

    private func makePanel() -> Panel {
        let panel = Panel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = Self.level
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        return panel
    }
}

extension Controller {
    func setIndicator(_ enabled: Bool) {
        do { try editSettings { $0.workspaceIndicator = enabled } } catch { notify(error.localizedDescription) }
    }

    func setRestoreDisplays(_ enabled: Bool) {
        do { try editSettings { $0.restoreDisplays = enabled } } catch { notify(error.localizedDescription) }
    }

    func setPeek(_ enabled: Bool) {
        do { try editSettings { $0.peekWorkspaces = enabled } } catch { notify(error.localizedDescription) }
    }
}
