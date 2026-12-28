import AppKit
import RektileBlood

extension Controller {
    /// A Carbon hotkey can arrive before the focus-change notification
    /// for the window the user just clicked. Verify the first move against
    /// AX off the main thread, then preserve the order of later keypresses.
    func receiveShortcut(_ binding: Shortcut) {
        guard isLive, recording == nil, binding.mode == bindingMode else { return }
        if shortcutTask != nil {
            pendingShortcuts.append(binding)
            return
        }
        // During a burst the requested selection is newer than AX. The
        // final placement will raise that selection when the burst ends.
        guard !placingFocus, binding.movesSelection else {
            trigger(binding, activate: true)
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

extension Shortcut {
    fileprivate var movesSelection: Bool {
        let text = Array(command.utf8)
        return rt_implicit_move(text, text.count) && blood_last_trap_code() == 0
    }
}
