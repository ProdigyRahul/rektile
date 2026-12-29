import AppKit
import RektileBlood

extension Controller {
    /// A Carbon hotkey can arrive before the focus-change notification
    /// for the window the user just clicked. Verify the first move against
    /// AX off the main thread, then preserve the order of later keypresses.
    func receiveShortcut(_ binding: Shortcut) {
        guard isLive, recording == nil, binding.mode == bindingMode, !followsTimeline(binding) else { return }
        if shortcutTask != nil {
            pendingShortcuts.append(binding)
            return
        }
        // During a burst the requested selection is newer than AX. The
        // final placement will raise that selection when the burst ends.
        guard !placingFocus, binding.movesSelection else {
            let before = engine
            pressedShortcut = binding
            trigger(binding, activate: true)
            pressedShortcut = nil
            peek = Peek(binding, from: before, to: self)
            awaitTimeline(binding)
            return
        }
        guard let pid = desktop.frontmost() else { return }
        if pid == getpid() {
            trigger(binding, activate: true)
            return
        }

        let requested = revision
        shortcutTask = Task { [weak self, server] in
            var actual = await server.visibleFocus(in: pid)
            guard let self, !Task.isCancelled else { return }
            if actual == nil && self.isLive && self.revision == requested && self.desktop.frontmost() == pid {
                // A newly opened window may not have been admitted yet.
                self.scheduleScan(.structure, immediately: true)
                await self.refreshTask?.value
                guard !Task.isCancelled else { return }
                actual = await server.visibleFocus(in: pid)
            }
            guard !Task.isCancelled else { return }
            let queued = self.pendingShortcuts
            self.pendingShortcuts.removeAll(keepingCapacity: true)
            self.shortcutTask = nil
            if self.isLive, self.revision == requested, self.desktop.frontmost() == pid,
                let actual, self.labels[actual]?.pid == pid,
                let tile = self.engine.tiles.first(where: { $0.id == actual }), !tile.sleeping,
                !tile.state.concealed,
                self.engine.screens.contains(where: { $0.page == tile.page })
            {
                if actual == self.engine.selected || self.perform("raise \(actual)", activate: false) {
                    self.trigger(binding, activate: true)
                }
            }
            for later in queued { self.receiveShortcut(later) }
        }
    }

    func cancelPendingShortcuts() {
        shortcutTask?.cancel()
        shortcutTask = nil
        pendingShortcuts.removeAll()
    }
}

/// A workspace key that is still held, and the way back to where it was
/// pressed. A short press switches as usual, without any delay.
struct Peek {
    static let shortest = Duration.milliseconds(350)
    fileprivate let binding: Shortcut
    fileprivate let origin: Engine
    fileprivate let focus: UInt64
    fileprivate let started = ContinuousClock.now

    @MainActor fileprivate init?(_ binding: Shortcut, from origin: Engine, to controller: Controller) {
        guard controller.config.peekWorkspaces, binding.then.isEmpty,
            binding.command.hasPrefix("workspace"), origin.page != controller.engine.page
        else { return nil }
        self.binding = binding
        self.origin = origin
        focus = controller.focusRevision
    }
}

extension Controller {
    /// Go back after a long press, unless the user did something meanwhile.
    func releaseShortcut(_ binding: Shortcut, held: Duration? = nil, clicked: Bool? = nil) {
        timelineTask?.cancel()
        guard let peek, peek.binding == binding else { return }
        self.peek = nil
        let duration = held ?? (.now - peek.started)
        guard isLive, duration >= Peek.shortest, focusRevision == peek.focus,
            !(clicked ?? Self.clicked(within: duration))
        else { return }
        let window = peek.origin.selected
        let page = peek.origin.page
        if engine.tiles.contains(where: { $0.id == window && $0.page == page && !$0.sleeping }) {
            perform("raise \(window)", activate: true)
        } else {
            perform("workspace -- " + engine.key(page), activate: true)
        }
        // A glance does not count for the key to the last workspace.
        engine.session.previous = peek.origin.session.previous
    }

    private static func clicked(within duration: Duration) -> Bool {
        let seconds = duration / .seconds(1)
        return [CGEventType.leftMouseDown, .rightMouseDown].contains {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) < seconds
        }
    }
}

extension Shortcut {
    fileprivate var movesSelection: Bool {
        let text = Array(command.utf8)
        return rt_implicit_move(text, text.count) && blood_last_trap_code() == 0
    }
}
