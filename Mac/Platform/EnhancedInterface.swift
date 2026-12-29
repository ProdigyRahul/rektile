import ApplicationServices
import os

/// VoiceOver and similar tools turn on an attribute that makes AppKit
/// animate the moves that another app asks for. A resize in the middle of one
/// ends it, and the window stays where it was. Turn it off for a placement.
///
/// A scan learns which apps have it on from a request it sends anyway, so a
/// placement in any other app costs nothing. Can be used from any thread.
final class EnhancedInterface: Sendable {
    fileprivate static let attribute = "AXEnhancedUserInterface"

    private struct Apps {
        var known: Set<pid_t> = []
        var paused: Set<pid_t> = []
    }

    private let apps = OSAllocatedUnfairLock(initialState: Apps())
    private let read: @Sendable (pid_t) -> Bool
    private let write: @Sendable (pid_t, Bool) -> Void

    init(
        read: @escaping @Sendable (pid_t) -> Bool = { AXUIElement.application($0).flag(attribute) },
        write: @escaping @Sendable (pid_t, Bool) -> Void = {
            // AppKit reports an error here even though it does as asked.
            _ = AXUIElement.application($0).setFlag(attribute, $1)
        }
    ) {
        self.read = read
        self.write = write
    }

    func learn(_ on: Bool, for pid: pid_t) {
        apps.withLock { apps in
            guard !apps.paused.contains(pid) else { return }
            if on { apps.known.insert(pid) } else { apps.known.remove(pid) }
        }
    }

    func forget(except running: Set<pid_t>) { apps.withLock { $0.known.formIntersection(running) } }

    /// Call this once per app and placement, before the first request, and
    /// end the pause after the last frame was read. Nil if there is nothing
    /// to turn off.
    func pause(_ pid: pid_t) -> Pause? {
        let begins = apps.withLock { $0.known.contains(pid) && $0.paused.insert(pid).inserted }
        guard begins else { return nil }
        // The tool can have quit since the last scan. Turning the attribute
        // back on would then leave it on for good, so look once more.
        guard read(pid) else {
            apps.withLock { apps in
                apps.paused.remove(pid)
                apps.known.remove(pid)
            }
            return nil
        }
        // A busy app can carry this out after the reply timed out, so the
        // pause has to be ended in any case.
        write(pid, false)
        return Pause(pid: pid, owner: self)
    }

    struct Pause: Sendable {
        fileprivate let pid: pid_t
        fileprivate let owner: EnhancedInterface

        func end() {
            owner.write(pid, true)
            owner.apps.withLock { _ = $0.paused.remove(pid) }
        }
    }
}

extension AXUIElement {
    struct Overview {
        var windows: [AXUIElement]?
        var focused: AXUIElement?
        var enhanced = false
    }

    /// What a scan has to know about an app, in one round trip.
    func overview(focus: Bool) -> Overview {
        var keys = [kAXWindowsAttribute, EnhancedInterface.attribute]
        if focus { keys.append(kAXFocusedWindowAttribute) }
        var raw: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(self, keys as CFArray, [], &raw) == .success,
            let values = raw as? [AnyObject], values.count == keys.count
        else { return Overview() }
        // A value that the app does not have is an error object instead.
        var result = Overview(windows: values[0] as? [AXUIElement], enhanced: values[1] as? Bool ?? false)
        if focus, CFGetTypeID(values[2]) == AXUIElementGetTypeID() {
            result.focused = (values[2] as! AXUIElement)
        }
        return result
    }
}
