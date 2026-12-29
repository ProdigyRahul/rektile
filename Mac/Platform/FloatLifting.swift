import AppKit
import RektileBlood

struct FloatLifting {
    var task: Task<Void, Never>?
    /// When each app was last asked to raise a window.
    var asked: [pid_t: ContinuousClock.Instant] = [:]
    /// Apps that came to the front when only a window was to be raised.
    var intrusive: Set<pid_t> = []
}

extension Engine {
    /// Floating windows that a tile beside the focused window may cover, and
    /// the windows snapped beside it.
    func windowsToLift(focused: UInt64, floats: Bool, snapped: Bool) -> [UInt64] {
        guard floats || snapped,
            tiles.contains(where: { $0.floating || $0.state.layer != 0 || $0.snap.page != 0 })
        else { return [] }
        var ids = [UInt64](repeating: 0, count: tiles.count)
        let count = rt_lifted_windows(
            screens, screens.count, tiles, tiles.count, focused, floats, snapped, session.gap, &ids, ids.count)
        return blood_last_trap_code() == 0 ? Array(ids.prefix(Int(count))) : []
    }
}

extension Controller {
    func setLiftsFloats(_ enabled: Bool) throws {
        try changeSnapping { $0.liftsFloats = enabled ? true : nil }
        liftFloats()
    }

    /// Only once macOS has confirmed the focus. Before that, the window that
    /// loses it would still end up above the floating ones.
    func liftFloats() {
        lifting.task?.cancel()
        guard isLive, confirmedFocus != 0 else { return }
        let ids = engine.windowsToLift(
            focused: confirmedFocus, floats: input.liftsFloats == true && !input.keymap.manual,
            snapped: input.snapping.together == true
        ).filter { id in
            labels[id].map { !lifting.intrusive.contains($0.pid) } ?? false
        }
        guard !ids.isEmpty else { return }
        for id in ids { if let pid = labels[id]?.pid { lifting.asked[pid] = .now } }
        lifting.task = Task { [server, confirmedFocus] in
            await server.lift(ids, below: confirmedFocus)
            // An app can report its new focus before macOS has moved the
            // window up, which then ends above these again.
            try? await Task.sleep(for: .milliseconds(120))
            await server.lift(ids, below: confirmedFocus)
        }
    }

    /// An app that activates itself when its window is raised would keep the
    /// keyboard. Go back, and leave its windows alone from then on.
    func returnsFocus(from pid: pid_t, clicked: Bool? = nil) -> Bool {
        guard let asked = lifting.asked.removeValue(forKey: pid), .now - asked < .milliseconds(400),
            confirmedFocus != 0, confirmedFocus == engine.selected, labels[confirmedFocus]?.pid != pid,
            !(clicked ?? Self.acted(within: .now - asked))
        else { return false }
        lifting.intrusive.insert(pid)
        apply(focus: true)
        return true
    }

    /// Whether a click or a key press may have asked for what just happened.
    private static func acted(within duration: Duration) -> Bool {
        [CGEventType.leftMouseDown, .rightMouseDown, .keyDown, .flagsChanged].contains {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0)
                < duration / .seconds(1)
        }
    }
}
