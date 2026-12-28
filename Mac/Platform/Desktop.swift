import AppKit

struct Display: Sendable, Identifiable {
    let id: UInt64
    let name: String
    let bounds: CGRect
    let usable: CGRect
    var builtIn = false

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
                builtIn: CGDisplayIsBuiltin(number.uint32Value) != 0)
        }
    }
}

struct ApplicationInfo: Sendable, Equatable {
    let pid: pid_t
    let name: String
    let bundleID: String
    let launched: TimeInterval
    let hidden: Bool

    @MainActor static func running() -> [ApplicationInfo] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, app.processIdentifier != getpid(),
                app.isFinishedLaunching, !app.isTerminated
            else { return nil }
            return ApplicationInfo(
                pid: app.processIdentifier, name: app.localizedName ?? "Window",
                bundleID: app.bundleIdentifier ?? "", launched: app.launchDate?.timeIntervalSince1970 ?? 0,
                hidden: app.isHidden)
        }.sorted { $0.pid < $1.pid }
    }
}

struct WindowLabel: Equatable, Sendable, Identifiable {
    let id: UInt64
    let name: String
    let bundleID: String
    let pid: pid_t

    @MainActor var icon: NSImage? {
        if pid > 0, let icon = NSRunningApplication(processIdentifier: pid)?.icon { return icon }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: app.path)
        }
        return nil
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
}

struct Inventory: Sendable {
    var seen: [ObservedWindow] = []
    var labels: [UInt64: WindowLabel] = [:]
    var active: UInt64 = 0
    var nativeFocus: UInt64 = 0
    var fullscreen: Set<UInt64> = []
}

/// The set of processes and work areas forms the desktop boundary. Tests
/// can supply one fixture PID so no user application is ever contacted.
@MainActor
struct DesktopSource {
    var controlsPointer = false
    var registersGlobalKeys = false
    var displays: () -> [Display] = { Display.connected() }
    var applications: () -> [ApplicationInfo] = { ApplicationInfo.running() }
    var frontmost: () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    var activate: (pid_t) -> Void = { pid in
        NSRunningApplication(processIdentifier: pid)?.activate(options: [])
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
