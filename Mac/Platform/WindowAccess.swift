import Foundation

/// The list in System Settings that lets Rektile arrange other apps' windows.
enum AccessPane: CaseIterable {
    /// macOS 26 and earlier.
    case accessibility
    /// The same list under the name it had from macOS 27.0 to 27.2.
    case deviceControl
    /// macOS 27.3 and later, where Accessibility only lists assistive apps.
    case protectionOverride

    init(_ version: OperatingSystemVersion) {
        switch (version.majorVersion, version.minorVersion) {
        case (28..., _), (27, 3...): self = .protectionOverride
        case (27, _): self = .deviceControl
        default: self = .accessibility
        }
    }

    static let current = AccessPane(ProcessInfo.processInfo.operatingSystemVersion)

    var title: String {
        switch self {
        case .accessibility: "Accessibility"
        case .deviceControl: "Device Control and Data Access"
        case .protectionOverride: "System & App Protection Override"
        }
    }

    var path: String { "Privacy & Security → " + title }

    /// What to do in the list. Earlier systems ask by themselves and add
    /// Rektile with a switch, so naming the list is enough there.
    var steps: String? {
        guard self == .protectionOverride else { return nil }
        return "Click +, choose Rektile, then Override System Protections to include every app."
    }

    var alternative: String? {
        guard self == .protectionOverride else { return nil }
        return "With Choose Apps, Rektile arranges only the apps you add and set to At Any Time."
    }

    func remedy(for apps: [ApplicationInfo]) -> String {
        let them = Set(apps.map(\.name)).count == 1 ? "it" : "them"
        return "In \(title), click ⓘ next to Rektile and set \(them) to At Any Time."
    }
}

/// How far macOS lets Rektile reach. Before 27.3 it was all or nothing.
enum AccessScope: Equatable {
    case none, chosenApps, allApps

    /// Plain trust is already true once a single app is allowed. `everyApp`
    /// is nil on systems that cannot limit access to chosen apps.
    init(trusted: Bool, everyApp: Bool?) {
        self = !trusted ? .none : everyApp == false ? .chosenApps : .allApps
    }

    /// The apps that macOS keeps Rektile away from. This only goes by what
    /// macOS says about each app. How an app answers proves nothing, because
    /// a slow, hidden or windowless one can look the same as a refused one.
    func blocked(
        in apps: [ApplicationInfo], ignoring ignored: Set<String>, allows: (String) -> Bool
    ) -> [ApplicationInfo] {
        guard self == .chosenApps else { return [] }
        // macOS cannot be asked about a process without a bundle identifier.
        return apps.filter {
            !$0.bundleID.isEmpty && !ignored.contains($0.bundleID) && !allows($0.bundleID)
        }
    }
}

/// Answers from macOS itself. None of them contacts another app or shows a
/// prompt. Access can change at any time, so they are never kept for long.
@MainActor
struct WindowAccess {
    var pane = AccessPane.current
    var trusted: () -> Bool = { Accessibility.trusted }
    var everyApp: () -> Bool? = { Accessibility.allows() }
    var allows: (String) -> Bool = { Accessibility.allows($0) ?? true }

    var scope: AccessScope {
        let trusted = trusted()
        return AccessScope(trusted: trusted, everyApp: trusted ? everyApp() : nil)
    }
}

extension ApplicationInfo {
    /// A scan keeps the known windows of a hidden app without contacting it.
    /// Do the same for a blocked one. A request to an app set to Ask First
    /// would make macOS ask the user again with every scan.
    var leftAlone: ApplicationInfo {
        ApplicationInfo(pid: pid, name: name, bundleID: bundleID, launched: launched, hidden: true)
    }
}

extension Array where Element == ApplicationInfo {
    /// "Mail", "Mail and Notes" or "Mail, Notes and 3 more apps".
    var summary: String {
        let names = Set(map(\.name)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        guard let last = names.last, names.count > 1 else { return names.first ?? "" }
        if names.count > 3 { return "\(names[0]), \(names[1]) and \(names.count - 2) more apps" }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }
}
