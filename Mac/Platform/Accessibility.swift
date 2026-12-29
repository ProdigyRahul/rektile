import AppKit
@preconcurrency import ApplicationServices

enum Accessibility {
    static var trusted: Bool { AXIsProcessTrusted() }

    /// The option that names an app, and its value for all of them. Both are
    /// public since macOS 27.3. Reading them by name keeps older SDKs working
    /// and finds nothing on earlier systems.
    private static let target: (option: String, everyApp: String)? = {
        func constant(_ name: String) -> String? {
            let anyLibrary = UnsafeMutableRawPointer(bitPattern: -2)
            guard let symbol = dlsym(anyLibrary, name) else { return nil }
            return symbol.assumingMemoryBound(to: CFString.self).pointee as String
        }
        guard let option = constant("kAXTrustedCheckOptionTargetBundleIdentifier"),
            let everyApp = constant("kAXTrustedCheckTargetAllApplications")
        else { return nil }
        return (option, everyApp)
    }()

    /// Whether macOS allows requests to one app, or to every app without a
    /// name. This asks macOS and not the app. Returns nil before macOS 27.3.
    static func allows(_ bundleID: String? = nil) -> Bool? {
        guard let target else { return nil }
        return AXIsProcessTrustedWithOptions([target.option: bundleID ?? target.everyApp] as CFDictionary)
    }

    /// Since macOS 27.3 this shows nothing. It only offers Rektile among the
    /// recent requests when the user adds an app in System Settings.
    @MainActor static func request() {
        var options: [String: Any] = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        if let target { options[target.option] = target.everyApp }
        let _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    /// The first link opens the right list under each of its names. If macOS
    /// drops it, open Privacy & Security, or at least System Settings.
    static let settingsLinks = [
        "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
        "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension",
        "file:///System/Applications/System%20Settings.app",
    ].compactMap(URL.init(string:))

    @MainActor static func openSettings(with open: (URL) -> Bool = { NSWorkspace.shared.open($0) }) {
        _ = settingsLinks.first(where: open)
    }

    /// False behind the lock screen, for a user who is switched out and
    /// while the displays are asleep.
    static var sessionIsVisible: Bool {
        guard CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return false }
        // There is no session to ask about without a window server.
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return true }
        return session["CGSSessionScreenIsLocked"] as? Bool != true
            && session[kCGSessionOnConsoleKey as String] as? Bool != false
    }

    private static func process(_ pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
    }

    /// Whether the process is still there and not on its way out.
    static func isRunning(_ pid: pid_t) -> Bool {
        guard let info = process(pid) else { return false }
        return info.pbi_status != UInt32(SZOMB) && info.pbi_flags & UInt32(PROC_FLAG_INEXIT) == 0
    }

    /// Identifies a process that macOS has no launch date for.
    static func startTime(_ pid: pid_t) -> TimeInterval {
        process(pid).map { TimeInterval($0.pbi_start_tvsec) } ?? 0
    }
}

extension Accessibility {
    /// The frames of a process's windows on every macOS Space, hidden ones
    /// included. This asks the window server and not the app.
    static func frames(of pid: pid_t) -> [CGRect] {
        let list = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { window in
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                let bounds = window[kCGWindowBounds as String] as? NSDictionary
            else { return nil }
            return CGRect(dictionaryRepresentation: bounds)
        }
    }
}

extension AXUIElement {
    static func application(_ pid: pid_t) -> AXUIElement {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.12)
        return app
    }

    func attribute(_ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, key as CFString, &value) == .success else { return nil }
        return value
    }

    /// A closed window's element is invalid for good. An unselected tab and
    /// a window on another macOS Space still answer.
    var status: AXError {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(self, kAXRoleAttribute as CFString, &value)
    }

    /// Nil if the app did not answer in time.
    func settable(_ key: String) -> Bool? {
        var result = DarwinBoolean(false)
        let status = AXUIElementIsAttributeSettable(self, key as CFString, &result)
        return status == .cannotComplete ? nil : status == .success && result.boolValue
    }

    func flag(_ key: String) -> Bool {
        attribute(key) as? Bool ?? false
    }

    func setFlag(_ key: String, _ value: Bool) -> Bool {
        AXUIElementSetAttributeValue(self, key as CFString, value ? kCFBooleanTrue : kCFBooleanFalse)
            == .success
    }

    var windows: [AXUIElement]? { attribute(kAXWindowsAttribute) as? [AXUIElement] }

    var focusedWindow: AXUIElement? { element(kAXFocusedWindowAttribute) }

    /// The window that a sheet is attached to.
    var parentWindow: AXUIElement? {
        guard attribute(kAXRoleAttribute) as? String == kAXSheetRole else { return nil }
        return element(kAXParentAttribute)
    }

    private func element(_ key: String) -> AXUIElement? {
        guard let value = attribute(key), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    enum Kind { case tile, dialog }

    /// Dialogs and windows of a fixed size float on their workspace. Panels
    /// and popups without any controls of their own are left alone. Nil also
    /// means that a busy app gave no full answer. The next scan asks again.
    var kind: Kind? {
        guard attribute(kAXRoleAttribute) as? String == kAXWindowRole, settable(kAXPositionAttribute) == true
        else { return nil }
        var subrole: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, kAXSubroleAttribute as CFString, &subrole) != .cannotComplete
        else { return nil }
        switch subrole as? String {
        case nil, kAXStandardWindowSubrole:
            guard let resizable = settable(kAXSizeAttribute) else { return nil }
            return !flag(kAXModalAttribute) && resizable ? .tile : .dialog
        case kAXDialogSubrole:
            let controls = [kAXCloseButtonAttribute, kAXDefaultButtonAttribute, kAXCancelButtonAttribute]
            return flag(kAXModalAttribute) || controls.contains { attribute($0) != nil } ? .dialog : nil
        default: return nil
        }
    }

    var movableWindow: Bool { kind == .tile }

    // An immutable array is safe to share across AX clients.
    nonisolated(unsafe) private static let snapshotKeys =
        [
            kAXPositionAttribute, kAXSizeAttribute, kAXMinimizedAttribute, "AXFullScreen",
        ] as CFArray

    /// Get bounds and state in one IPC round trip. AX can return per-field
    /// error objects, so check value types before unpacking either pointer.
    func snapshot() -> WindowSnapshot? {
        var raw: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(self, Self.snapshotKeys, [], &raw) == .success,
            let raw, CFArrayGetCount(raw) == 4
        else { return nil }
        let values = raw as NSArray
        let position = values[0] as AnyObject
        let dimensions = values[1] as AnyObject
        guard CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(dimensions) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
            AXValueGetValue(dimensions as! AXValue, .cgSize, &size),
            point.x.isFinite, point.y.isFinite, abs(point.x) < 1_000_000, abs(point.y) < 1_000_000,
            (1...1_000_000).contains(size.width), (1...1_000_000).contains(size.height)
        else { return nil }
        return WindowSnapshot(
            rect: CGRect(origin: point, size: size),
            minimized: values[2] as? Bool ?? false, fullscreen: values[3] as? Bool ?? false)
    }

    @discardableResult func position(_ point: CGPoint) -> Bool {
        var value = point
        guard let p = AXValueCreate(.cgPoint, &value) else { return false }
        return AXUIElementSetAttributeValue(self, kAXPositionAttribute as CFString, p) == .success
    }

    @discardableResult private func resize(_ size: CGSize) -> Bool {
        var value = size
        guard let s = AXValueCreate(.cgSize, &value) else { return false }
        return AXUIElementSetAttributeValue(self, kAXSizeAttribute as CFString, s) == .success
    }

    /// Reshaping a tile on one display often grows one axis and shrinks
    /// the other. Ask for the final origin and size directly, and leave it
    /// to `settleTile` to check them.
    func requestTile(_ target: CGRect, from current: CGRect, in area: CGRect) {
        // Moving a full-height window down first can pin it against the
        // Dock. Shrink its height first, or move up before growth.
        let shrinkAtDock = target.height < current.height && target.maxY >= area.maxY - 1
        if shrinkAtDock {
            if resizeOnce(target, from: current, in: area) == nil, resize(target.size),
                current.origin != target.origin
            {
                position(target.origin)
            }
        } else if current.origin == target.origin || position(target.origin) {
            resize(target.size)
        }
    }

    /// If the app clamped the origin or the size, retry from the measured
    /// frame with staged placement. Returns nil if the window isn't usable.
    func settleTile(_ target: CGRect, at actual: WindowSnapshot?, in area: CGRect) -> WindowSnapshot? {
        guard let actual, !actual.minimized, !actual.fullscreen else { return nil }
        if actual.rect.approximatelyEquals(target) { return actual }
        guard place(target, from: actual.rect, visible: area) else { return nil }
        return snapshot()
    }

    /// A move is cheap, but each resize makes the app lay out and draw its
    /// window again. If the window can stay inside the usable area the whole
    /// way, resize it only once: after the move, before it, or in between
    /// after sliding to the target column. Returns nil without touching the
    /// window if there is no such path.
    private func resizeOnce(_ target: CGRect, from actual: CGRect, in area: CGRect) -> Bool? {
        guard area.contains(target) else { return nil }
        func fits(_ origin: CGPoint) -> Bool {
            let grown = CGRect(origin: origin, size: target.size)
            // Growth right at the Dock edge can be clamped by a point.
            return area.contains(CGRect(origin: origin, size: actual.size)) && area.contains(grown)
                && (target.height <= actual.height || origin == target.origin || grown.maxY <= area.maxY - 1)
        }
        let column = CGPoint(x: target.minX, y: actual.minY)
        // Shrinking first leaves less to redraw during the move.
        let shrinking = target.width <= actual.width && target.height <= actual.height
        let choices =
            shrinking ? [actual.origin, target.origin, column] : [target.origin, actual.origin, column]
        guard let origin = choices.first(where: fits) else { return nil }
        // Still move a window that refuses to change its size, then ask
        // once more in case the app was only slow to answer.
        let moved = origin == actual.origin || position(origin)
        var sized = resize(target.size)
        let aligned = origin == target.origin || position(target.origin)
        if !sized { sized = resize(target.size) }
        return moved && sized && aligned
    }

    /// Shrink before moving across a screen edge, then request the final
    /// size on the destination screen. Some apps clamp to their own minimum.
    @discardableResult func place(_ target: CGRect, from actual: CGRect, visible: CGRect? = nil) -> Bool {
        if target.approximatelyEquals(actual) { return true }
        let changingSize = abs(actual.width - target.width) > 1 || abs(actual.height - target.height) > 1
        // AppKit can clamp a growing frame one point short at the Dock
        // edge. Grow above that edge first, then align the finished window.
        // Do not nudge full-height frames into the menu bar.
        if let visible, changingSize, target.height > actual.height, target.minY >= visible.minY + 1,
            abs(target.maxY - visible.maxY) < 0.5
        {
            let candidate = CGRect(origin: actual.origin, size: target.size)
            if visible.contains(candidate) && candidate.maxY <= visible.maxY - 1, resize(target.size) {
                return position(target.origin)
            }
            let staging = CGPoint(x: target.minX, y: target.minY - 1)
            if position(staging) {
                let sized = resize(target.size)
                let moved = position(target.origin)
                return sized && moved
            }
        }
        if let visible, changingSize, let placed = resizeOnce(target, from: actual, in: visible) {
            return placed
        }
        // Shrinking a window parked at the left edge would take it off the
        // screen altogether, and macOS then ignores the new size.
        if actual.maxX <= target.minX + 2, visible?.contains(actual.origin) != true {
            let moved = position(target.origin)
            return resize(target.size) && moved
        }
        var sized = !changingSize
        if changingSize && (actual.width > target.width || actual.height > target.height) {
            let intermediate = CGSize(
                width: min(actual.width, target.width), height: min(actual.height, target.height))
            let shrunk = resize(intermediate)
            sized = shrunk && intermediate == target.size
        }
        let moved = target.origin == actual.origin || position(target.origin)
        if !sized { sized = resize(target.size) }
        return moved && sized
    }

    func raise() -> Bool {
        // AppKit normally makes the raised window main in one action.
        // Some applications require setting AXMain explicitly as well.
        let raised = AXUIElementPerformAction(self, kAXRaiseAction as CFString) == .success
        if raised && flag(kAXMainAttribute) { return true }
        let main = setFlag(kAXMainAttribute, true)
        return raised || (main && AXUIElementPerformAction(self, kAXRaiseAction as CFString) == .success)
    }
}

struct WindowSnapshot: Sendable {
    let rect: CGRect
    let minimized: Bool
    let fullscreen: Bool
}
