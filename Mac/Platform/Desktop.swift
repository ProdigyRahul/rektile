import AppKit

struct Display: Sendable, Identifiable, Equatable {
    let id: UInt64
    let name: String
    let bounds: CGRect
    let usable: CGRect
    var builtIn = false
    var dockAtRight = false
    /// Stays the same when a display is connected again, unlike the number.
    var uuid: String?

    var identity: String { uuid ?? String(id) }
    var workArea: WorkArea { WorkArea(id: id, area: Frame(usable), page: 0) }

    // AppKit uses a bottom-left origin. The global AX origin is the top
    // left of the menu-bar display even when another monitor sits above it.
    static func accessibilityRect(_ frame: CGRect, primaryTop: CGFloat) -> CGRect {
        CGRect(x: frame.minX, y: primaryTop - frame.maxY, width: frame.width, height: frame.height)
    }

    @MainActor static func connected() -> [Display] {
        guard let primaryTop = NSScreen.screens.first?.frame.maxY else { return [] }
        return NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            return Display(
                id: number.uint64Value, name: screen.localizedName,
                bounds: accessibilityRect(screen.frame, primaryTop: primaryTop),
                usable: accessibilityRect(screen.visibleFrame, primaryTop: primaryTop),
                builtIn: CGDisplayIsBuiltin(number.uint32Value) != 0,
                dockAtRight: screen.visibleFrame.maxX < screen.frame.maxX - 1,
                uuid: CGDisplayCreateUUIDFromDisplayID(number.uint32Value).flatMap {
                    CFUUIDCreateString(nil, $0.takeRetainedValue()) as String?
                })
        }
    }
}

extension Array where Element == Display {
    /// The screen edge that hidden windows are moved to, one point short of
    /// disappearing. macOS pushes a window back out from under a Dock on
    /// the right, so then they go to the left edge.
    func parking(_ size: CGSize) -> CGPoint {
        guard let right = self.max(by: { $0.bounds.maxX < $1.bounds.maxX }),
            let left = self.min(by: { $0.bounds.minX < $1.bounds.minX })
        else { return .zero }
        let edge = right.dockAtRight ? left : right
        // AppKit keeps a title bar above the Dock. Requesting the
        // physical bottom edge instead forces a clamp and makes the
        // preflight record stale before the first move has completed.
        return CGPoint(
            x: right.dockAtRight ? left.bounds.minX - size.width + 1 : right.bounds.maxX - 1,
            y: Swift.max(edge.usable.minY, edge.usable.maxY - 32))
    }

    /// A frame to give back to a window. Its display may be gone, or an app
    /// may have opened the window where Rektile had hidden it.
    func reachable(_ frame: CGRect, or fallback: CGRect) -> CGRect {
        func shows(_ rect: CGRect) -> Bool {
            contains {
                let part = $0.bounds.intersection(rect)
                return !part.isNull && part.width >= 80 && part.height >= 40
            }
        }
        if isEmpty || shows(frame) { return frame }
        if shows(fallback) { return fallback }
        let area = self[0].usable
        let size = CGSize(
            width: Swift.min(frame.width, area.width), height: Swift.min(frame.height, area.height))
        return CGRect(
            origin: CGPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2), size: size)
    }
}

/// macOS reuses process identifiers, so one alone names nothing for long.
struct ProcessIdentity: Hashable, Sendable {
    let pid: pid_t
    let launched: TimeInterval
}

struct ApplicationInfo: Sendable, Equatable {
    let pid: pid_t
    let name: String
    let bundleID: String
    let launched: TimeInterval
    let hidden: Bool

    var process: ProcessIdentity { ProcessIdentity(pid: pid, launched: launched) }

    /// macOS asks LaunchServices about each process, which takes about 10 ms.
    /// The list and its items are documented as safe to read on any thread.
    static func running() -> [ApplicationInfo] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, app.processIdentifier != getpid(),
                app.isFinishedLaunching, !app.isTerminated
            else { return nil }
            return ApplicationInfo(
                pid: app.processIdentifier, name: app.localizedName ?? "Window",
                bundleID: app.bundleIdentifier ?? "",
                launched: app.launchDate?.timeIntervalSince1970
                    ?? Accessibility.startTime(app.processIdentifier),
                hidden: app.isHidden)
        }.sorted { $0.pid < $1.pid }
    }
}

extension NSRunningApplication {
    /// The app with this process, or nil once it has quit. For up to a
    /// millisecond after any process quits, macOS finds no app by its number.
    /// Its list of apps is complete even then.
    static func find(
        _ pid: pid_t, byNumber: (pid_t) -> NSRunningApplication? = { .init(processIdentifier: $0) }
    ) -> NSRunningApplication? {
        guard pid > 0, Accessibility.isRunning(pid) else { return nil }
        return byNumber(pid)
            ?? NSWorkspace.shared.runningApplications.first { $0.processIdentifier == pid }
    }
}

struct WindowLabel: Equatable, Sendable, Identifiable {
    let id: UInt64
    let name: String
    let bundleID: String
    let pid: pid_t

    @MainActor private static let icons: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 64
        return cache
    }()

    @MainActor static func clearIcons() { icons.removeAllObjects() }

    /// Panels and the workspace indicator show icons as well. Keep
    /// them only as long as a window is there to use them.
    @MainActor static func releaseIcons() {
        let shown = NSApplication.shared.windows.contains {
            $0.isVisible && ($0 is ControlWindow || $0 is TransientPanel || $0 is WindowTabs.Panel)
        }
        if !shown { clearIcons() }
    }

    @MainActor var icon: NSImage? {
        let key = "\(pid)/\(bundleID)" as NSString
        if let cached = Self.icons.object(forKey: key) { return cached }
        let icon: NSImage?
        if pid > 0, let image = NSRunningApplication.find(pid)?.icon {
            icon = image
        } else if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            icon = NSWorkspace.shared.icon(forFile: app.path)
        } else {
            icon = nil
        }
        if let icon { Self.icons.setObject(icon, forKey: key) }
        return icon
    }
}

struct AppRule: Codable, Hashable, Identifiable, Sendable {
    enum Behavior: String, Codable, CaseIterable, Sendable {
        case tile, float, ignore
    }

    var id: String { bundleID }
    var bundleID: String
    var behavior: Behavior
    var workspace: Int?
    /// Off for apps that need every key, such as a remote desktop.
    var shortcuts = true
}

struct Inventory: Sendable {
    var seen: [ObservedWindow] = []
    var labels: [UInt64: WindowLabel] = [:]
    var active: UInt64 = 0
    /// Where the active window was in the scan before this one.
    var activeBefore: CGRect?
    var parkedFocus: UInt64 = 0
    /// The focused window, if its app had not answered when it was raised.
    var lateFocus: UInt64 = 0
    var nativeFocus: UInt64 = 0
    var fullscreen: Set<UInt64> = []
    /// Windows recognized from the previous session, and the frame each one
    /// has when it floats.
    var returned: [UInt64: CGRect] = [:]
    /// An app did not answer, so its windows are listed as they were.
    var incomplete = false
    /// The desktop could not be read, so nothing in here is meaningful.
    var unavailable = false
}

/// The set of processes and work areas forms the desktop boundary. Tests
/// can supply one fixture PID so no user application is ever contacted.
@MainActor
struct DesktopSource {
    var controlsPointer = false
    var registersGlobalKeys = false
    var focusEmptyWorkspace: () -> Void = {}
    var displays: () -> [Display] = { Display.connected() }
    var applications: @MainActor () async -> [ApplicationInfo] = {
        await Task.detached(priority: .userInitiated) { ApplicationInfo.running() }.value
    }
    var frontmost: () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    /// Whether the app stopped being in front because it quit or was hidden.
    var departed: (pid_t) -> Bool = { pid in
        guard let app = NSRunningApplication.find(pid) else { return true }
        return app.isTerminated || app.isHidden
    }
    var activate: (pid_t) -> Void = { pid in
        NSRunningApplication.find(pid)?.activate(options: [])
    }
    /// Opens an app by its bundle identifier, behind the others.
    var open: ((String) async throws -> Void)?
    /// Whether a display is still plugged in. macOS moves the windows of a
    /// lost display before AppKit reports the change.
    var isConnected: (Display) -> Bool = {
        CGDisplayIsOnline($0.screenNumber) != 0
    }
    /// The windows on screen at a point, front to back.
    var windows: (CGPoint) -> [OnScreenWindow] = { OnScreenWindow.stack(at: $0) }
    var secureInput: () -> SecureInput? = { SecureInput.current() }
    var sessionIsVisible: () -> Bool = { Accessibility.sessionIsVisible }

    /// The Mac itself. Swift 6.1 crashes if this is a default argument.
    static var real: Self {
        Self(
            controlsPointer: true, registersGlobalKeys: true, focusEmptyWorkspace: { NSApp.activate() },
            open: { bundleID in try await InstalledApplication.open(bundleID) })
    }
}

extension Array where Element == Display {
    var sortedForTiling: [Display] {
        sorted {
            if $0.bounds.minX == $1.bounds.minX { return $0.bounds.minY < $1.bounds.minY }
            return $0.bounds.minX < $1.bounds.minX
        }
    }

    func matches(_ display: Display, pattern: String) -> Bool {
        switch pattern {
        case "main": return first?.id == display.id
        case "secondary": return count == 2 && last?.id == display.id
        case "built-in": return display.builtIn
        default:
            if let index = Int(pattern) {
                return index > 0 && index <= count && sortedForTiling[index - 1].id == display.id
            }
            return display.name.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    func resolve(_ patterns: [String]) -> Display? {
        let ordered = sortedForTiling
        for pattern in patterns {
            if let display = ordered.first(where: { matches($0, pattern: pattern) }) { return display }
        }
        return nil
    }
}
