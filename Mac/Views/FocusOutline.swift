import AppKit

/// A line around the window with the keyboard. Its panel lies right below
/// that window, so nothing covers the content, and clicks go through it.
@MainActor final class FocusOutline {
    enum Mode: String, Codable, CaseIterable {
        /// For a moment after the focus moved.
        case flash
        case always
    }

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    /// What macOS shows, which can differ from what an app was asked for.
    struct Target: Equatable, Sendable {
        let number: Int
        let frame: CGRect

        /// The window at a tile, or else the front window of its app.
        static func find(pid: pid_t, frame: CGRect, in list: [[String: Any]]) -> Self? {
            let own = list.compactMap { window -> Self? in
                guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                    (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                    let number = (window[kCGWindowNumber as String] as? NSNumber)?.intValue,
                    let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                    let rect = CGRect(dictionaryRepresentation: bounds), rect.width > 60, rect.height > 40
                else { return nil }
                return Self(number: number, frame: rect)
            }
            return own.first { $0.frame.approximatelyEquals(frame, tolerance: 3) } ?? own.first
        }

        /// Asking for the list takes up to a few milliseconds.
        nonisolated static func find(pid: pid_t, frame: CGRect) async -> Self? {
            let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
            return find(
                pid: pid, frame: frame,
                in: CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? [])
        }
    }

    static let width: CGFloat = 3
    /// How far the line reaches below the window, to meet its round corners.
    private static let overlap: CGFloat = 6

    private var panel: Panel?
    private var shown: (id: UInt64, frame: CGRect)?
    private var task: Task<Void, Never>?
    var windowNumber: Int? { panel.flatMap { $0.isVisible ? $0.windowNumber : nil } }
    var frame: CGRect? { panel.flatMap { $0.isVisible ? $0.frame : nil } }

    /// `placed` says that Rektile has just focused the selected window, which
    /// macOS confirms a little later.
    func update(_ owner: Controller, placed: Bool = false) {
        guard let mode = owner.input.outline, owner.isLive else {
            if panel != nil { stop() }
            return
        }
        let id = owner.engine.selected
        guard id != 0, placed || owner.confirmedFocus != 0, !owner.isDragging, !owner.fullscreen.contains(id),
            let pid = owner.labels[id]?.pid, let tile = owner.engine.selectedTile, !tile.sleeping,
            !tile.state.concealed, owner.engine.visiblePages.contains(tile.page)
        else { return hide() }
        // Wait until it is certain which window has the keyboard.
        guard placed || owner.confirmedFocus == id else { return }
        let frame = tile.frame.rect
        if let shown, shown.id == id, mode == .flash || shown.frame == frame { return }
        shown = (id, frame)
        task?.cancel()
        task = Task { [weak self] in
            // Its app can answer before macOS has moved the window.
            for delay in [0, 120] {
                if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
                guard !Task.isCancelled else { return }
                let target = await Target.find(pid: pid, frame: frame)
                guard let self, !Task.isCancelled else { return }
                if let target { self.show(around: target) }
            }
            guard mode == .flash else { return }
            try? await Task.sleep(for: .milliseconds(380))
            guard let self, !Task.isCancelled else { return }
            await self.fade()
        }
    }

    func stop() {
        hide()
        panel = nil
    }

    private func hide() {
        task?.cancel()
        task = nil
        shown = nil
        panel?.orderOut(nil)
    }

    private func show(around target: Target) {
        guard let top = NSScreen.screens.first?.frame.maxY else { return }
        let panel = panel ?? makePanel()
        self.panel = panel
        let frame = Display.accessibilityRect(
            target.frame.insetBy(dx: -Self.width, dy: -Self.width), primaryTop: top)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        panel.contentView?.layer?.opacity = 1
        panel.order(.below, relativeTo: target.number)
    }

    private func fade() async {
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.18)
            panel?.contentView?.layer?.opacity = 0
            CATransaction.commit()
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
        }
        panel?.orderOut(nil)
    }

    private func makePanel() -> Panel {
        let panel = Panel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Focus outline"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.level = .normal
        panel.collectionBehavior = [.transient, .ignoresCycle, .fullScreenNone]
        // The shadow of the window falls on the line. Use the brighter red.
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.contentView = Line()
        return panel
    }

    /// Core Animation draws the line, so no bitmap of the window's size exists.
    private final class Line: NSView {
        init() {
            super.init(frame: .zero)
            wantsLayer = true
        }

        required init?(coder: NSCoder) { nil }

        override var wantsUpdateLayer: Bool { true }

        override func updateLayer() {
            layer?.borderWidth = FocusOutline.width + FocusOutline.overlap
            layer?.borderColor = NSColor(Ink.mark).cgColor
            layer?.cornerCurve = .continuous
            // Windows are rounder since macOS 26.
            if #available(macOS 26, *) { layer?.cornerRadius = 19 } else { layer?.cornerRadius = 13 }
        }
    }
}

extension Controller {
    func setOutline(_ mode: FocusOutline.Mode?) throws {
        try changeSnapping { $0.outline = mode }
        outline.stop()
        outline.update(self)
    }
}
