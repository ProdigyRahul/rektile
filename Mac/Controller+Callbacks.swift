import AppKit

extension Controller {
    func callback(_ commands: [String]) {
        guard isLive, !inCallback, !commands.isEmpty else { return }
        inCallback = true
        defer { inCallback = false }
        for action in commands {
            do { try dispatch(action, activate: false) } catch { notify(error.localizedDescription) }
        }
    }

    func followMonitor(from previous: UInt64?) {
        guard previous != engine.currentScreen?.id, let mouse = aero?.mouse, !mouse.isEmpty else { return }
        try? moveMouse(String(mouse.dropFirst("move-mouse ".count)))
    }

    func refreshProfileIfNeeded() {
        guard input.keymap == .personal, aero?.watch == true, persistent,
            let url = try? AeroProfile.personalURL(),
            let timestamp = try? url.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
        else { return }
        defer { profileRevision = timestamp }
        guard let prior = profileRevision, prior != timestamp else { return }
        do { try reload() } catch { notify(error.localizedDescription) }
    }

    func handleHide(_ app: NSRunningApplication) {
        guard isLive, aero?.unhide == true, labels.values.contains(where: { $0.pid == app.processIdentifier })
        else { return }
        // Only respond to a hide notification from a managed application.
        // Apps that were already hidden at session start stay hidden.
        app.unhide()
    }

    func trackPointer() {
        gestures.configure(self)
        swipes.configure(self)
        updateLauncher()
        followPointer()
    }

    func followPointer() {
        guard isLive && focusFollowsMouse && desktop.controlsPointer else {
            pointerTask?.cancel()
            pointerTask = nil
            return
        }
        guard pointerTask == nil else { return }
        pointerTask = Task { [weak self] in
            var rest = PointerRest()
            while !Task.isCancelled {
                try? await Task.sleep(for: rest.interval, tolerance: rest.interval / 4)
                guard let self, !Task.isCancelled, self.isLive else { return }
                guard NSEvent.pressedMouseButtons == 0, !NSApp.isActive,
                    let point = CGEvent(source: nil)?.location
                else {
                    rest.interrupt()
                    continue
                }
                if rest.settles(at: point, focus: self.focusRevision), let id = self.windowToFocus(at: point) {
                    self.perform("raise \(id)", activate: true, automatic: true)
                }
            }
        }
    }
}
