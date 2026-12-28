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
        updateLauncher()
        guard isLive && aero?.focusMouse == true && desktop.controlsPointer else {
            pointerTask?.cancel()
            pointerTask = nil
            return
        }
        guard pointerTask == nil else { return }
        pointerTask = Task { [weak self] in
            var last: CGPoint?
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(65))
                guard let self, !Task.isCancelled, self.isLive else { return }
                guard NSEvent.pressedMouseButtons == 0, !NSApp.isActive,
                    let point = CGEvent(source: nil)?.location, point != last
                else { continue }
                last = point
                guard let display = self.engine.screens.first(where: { $0.area.rect.contains(point) }) else {
                    continue
                }
                let visible = self.engine.tiles.filter {
                    $0.page == display.page && !$0.sleeping && !$0.state.concealed
                        && $0.frame.rect.contains(point)
                }
                if visible.contains(where: { $0.id == self.engine.selected }) { continue }
                if let top = visible.max(by: { $0.recency < $1.recency }) {
                    self.perform("raise \(top.id)", activate: true)
                }
            }
        }
    }
}
