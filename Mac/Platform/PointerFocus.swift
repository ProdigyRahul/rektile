import AppKit
import RektileBlood

/// One window that macOS shows at a point. Titles are never read.
struct OnScreenWindow: Equatable {
    let pid: pid_t
    let frame: CGRect

    /// Every visible window at the point, front to back.
    @MainActor static func stack(at point: CGPoint) -> [Self] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        return stack(at: point, in: list, dock: dock?.processIdentifier)
    }

    /// The Dock keeps a clear layer over the whole display, in front of
    /// every ordinary window. Its windows never say what the user sees. The
    /// workspace indicator is in front too, but the pointer goes through it.
    static func stack(at point: CGPoint, in list: [[String: Any]], dock: pid_t?) -> [Self] {
        list.compactMap { window in
            guard let pid = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, pid != dock,
                (window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1 > 0,
                pid != getpid()
                    || (window[kCGWindowLayer as String] as? NSNumber)?.intValue
                        != WorkspaceIndicator.level.rawValue,
                let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds), frame.contains(point)
            else { return nil }
            return Self(pid: pid, frame: frame)
        }
    }

    /// Whether the tile itself is in front. A dialog of the same app can
    /// cover it too, so look for the app's window that fits the tile best.
    static func shows(_ tile: CGRect, of pid: pid_t, in stack: [Self]) -> Bool {
        guard let front = stack.first, front.pid == pid else { return false }
        func distance(_ frame: CGRect) -> CGFloat {
            abs(frame.minX - tile.minX) + abs(frame.minY - tile.minY) + abs(frame.maxX - tile.maxX)
                + abs(frame.maxY - tile.maxY)
        }
        return stack.allSatisfy { $0.pid != pid || distance(front.frame) <= distance($0.frame) }
    }
}

/// Tells when the pointer moved and then came to rest. Passing over a tile,
/// for example on the way to the menu bar, must not switch the active app.
struct PointerRest {
    private var point: CGPoint?
    private var focus: UInt64 = 0
    private var samples = 0
    private var moved = false
    private var still = 0

    /// A pointer that has not moved for two seconds needs less attention.
    var interval: Duration { .milliseconds(still < 30 ? 65 : 200) }

    /// True once per movement, on the second sample in the same place. A
    /// selection made in the meantime, for example with a key, wins.
    mutating func settles(at next: CGPoint, focus current: UInt64) -> Bool {
        guard point == next else {
            moved = point != nil
            point = next
            focus = current
            samples = 0
            still = 0
            return false
        }
        still += 1
        guard moved else { return false }
        samples += 1
        guard samples >= 2 else { return false }
        moved = false
        return focus == current
    }

    /// After a click or a drag, wait for the pointer to move again.
    mutating func interrupt() { self = Self() }
}

extension Engine {
    /// The window of a visible workspace at a point, or zero.
    func window(at point: CGPoint) -> UInt64 {
        let id = rt_pointer_window(
            screens, screens.count, tiles, tiles.count, selected, Int64(floor(point.x)), Int64(floor(point.y)))
        return blood_last_trap_code() == 0 ? id : 0
    }
}

extension Controller {
    var focusFollowsMouse: Bool {
        !input.keymap.manual && (config.focusFollowsMouse || aero?.focusMouse == true)
    }

    func setFocusFollowsMouse(_ enabled: Bool) {
        do {
            try editSettings { $0.focusFollowsMouse = enabled }
            trackPointer()
        } catch { notify(error.localizedDescription) }
    }

    /// The window to select once the pointer rests. macOS is only asked for
    /// its windows when the engine has a candidate that is not selected yet.
    func windowToFocus(at point: CGPoint) -> UInt64? {
        let id = engine.window(at: point)
        guard id != 0, id != engine.selected, let tile = engine.tiles.first(where: { $0.id == id }),
            let pid = labels[id]?.pid,
            OnScreenWindow.shows(tile.frame.rect, of: pid, in: desktop.windows(point))
        else { return nil }
        return id
    }
}
