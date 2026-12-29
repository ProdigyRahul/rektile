import Foundation
import Testing

@testable import Rektile

private func app(_ pid: pid_t, _ name: String, bundleID: String? = nil, hidden: Bool = false)
    -> ApplicationInfo
{
    ApplicationInfo(
        pid: pid, name: name, bundleID: bundleID ?? "example." + name, launched: 1, hidden: hidden)
}

@MainActor
struct WindowAccessTests {
    @Test(arguments: [
        (15, 0, AccessPane.accessibility), (15, 7, .accessibility), (26, 0, .accessibility),
        (26, 7, .accessibility), (27, 0, .deviceControl), (27, 2, .deviceControl),
        (27, 3, .protectionOverride), (27, 4, .protectionOverride), (28, 0, .protectionOverride),
    ])
    func paneFollowsTheSystemVersion(major: Int, minor: Int, pane: AccessPane) {
        #expect(AccessPane(.init(majorVersion: major, minorVersion: minor, patchVersion: 1)) == pane)
    }

    @Test func onlyTheNewPaneNeedsSteps() throws {
        #expect(AccessPane.accessibility.path == "Privacy & Security → Accessibility")
        #expect(AccessPane.deviceControl.path == "Privacy & Security → Device Control and Data Access")
        #expect(
            AccessPane.protectionOverride.path == "Privacy & Security → System & App Protection Override")
        #expect(AccessPane.allCases.filter { $0.steps != nil } == [.protectionOverride])
        let steps = try #require(AccessPane.protectionOverride.steps)
        #expect(steps.contains("Click +") && steps.contains("Override System Protections"))
    }

    @Test func trustInOneAppIsNotTrustInAll() {
        #expect(AccessScope(trusted: false, everyApp: nil) == .none)
        #expect(AccessScope(trusted: false, everyApp: false) == .none)
        #expect(AccessScope(trusted: true, everyApp: false) == .chosenApps)
        #expect(AccessScope(trusted: true, everyApp: true) == .allApps)
        // Before macOS 27.3 there is no such question.
        #expect(AccessScope(trusted: true, everyApp: nil) == .allApps)
        var access = WindowAccess()
        access.trusted = { false }
        access.everyApp = {
            Issue.record("Nothing is allowed, so do not ask about every app.")
            return true
        }
        #expect(access.scope == .none)
    }

    @Test func onlyMacOSDecidesWhichAppsAreBlocked() {
        let apps = [
            app(1, "Mail"), app(2, "Notes", hidden: true), app(3, "Maps"), app(4, "Music", hidden: true),
            app(5, "Tool", bundleID: ""), app(6, "Photos"),
        ]
        var asked: [String] = []
        let blocked = AccessScope.chosenApps.blocked(in: apps, ignoring: ["example.Photos"]) {
            asked.append($0)
            return ["example.Mail", "example.Notes"].contains($0)
        }
        // Being hidden neither blocks Notes nor excuses Music.
        #expect(blocked.map(\.pid) == [3, 4])
        #expect(asked == ["example.Mail", "example.Notes", "example.Maps", "example.Music"])
        for scope in [AccessScope.none, .allApps] {
            let none = scope.blocked(in: apps, ignoring: []) { _ in
                Issue.record("Full and missing access need no question for each app.")
                return false
            }
            #expect(none.isEmpty)
        }
    }

    @Test func blockedAppsAreNamedBriefly() {
        #expect([ApplicationInfo]().summary == "")
        #expect([app(1, "Mail")].summary == "Mail")
        #expect([app(1, "Mail"), app(2, "Mail")].summary == "Mail")
        #expect([app(1, "Notes"), app(2, "Mail")].summary == "Mail and Notes")
        #expect([app(1, "Notes"), app(2, "Mail"), app(3, "Maps")].summary == "Mail, Maps and Notes")
        let many = ["Notes", "Mail", "Maps", "Music"].enumerated().map { app(pid_t($0.offset), $0.element) }
        #expect(many.summary == "Mail, Maps and 2 more apps")
        #expect(
            AccessPane.protectionOverride.remedy(for: [app(1, "Mail"), app(2, "Mail")]).contains("set it to"))
        #expect(AccessPane.protectionOverride.remedy(for: many).contains("set them to"))
    }

    @Test func settingsFallBackUntilALinkOpens() {
        #expect(Accessibility.settingsLinks.count == 3)
        #expect(Accessibility.settingsLinks.last?.isFileURL == true)
        for working in 0..<4 {
            var tried: [URL] = []
            Accessibility.openSettings { url in
                tried.append(url)
                return tried.count == working + 1
            }
            #expect(tried == Array(Accessibility.settingsLinks.prefix(working + 1)))
        }
    }

    /// Uses process identifiers that do not exist, so no app is contacted.
    @Test func blockedAppsAreLeftAloneUntilMacOSAllowsThem() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let mail = app(9_999_991, "Mail")
        let notes = app(9_999_992, "Notes")
        let area = CGRect(x: 0, y: 0, width: 1200, height: 800)
        let controller = try Controller(
            store: SettingsStore(directory: directory), support: directory,
            desktop: DesktopSource(
                displays: { [Display(id: 1, name: "Test", bounds: area, usable: area)] },
                applications: { [mail, notes] }, frontmost: { nil }, activate: { _ in }))
        var allowed: Set<String> = []
        var everyApp = false
        controller.access.pane = .protectionOverride
        controller.access.trusted = { true }
        controller.access.everyApp = { everyApp }
        controller.access.allows = { allowed.contains($0) }

        controller.start(prompt: false)
        #expect(controller.isLive && controller.accessScope == .chosenApps)
        try await wait { controller.blockedApps == [mail, notes] }
        // An app that was asked to report its windows would be listed here,
        // because neither process can answer.
        try await wait { !controller.knownApps.isEmpty }
        #expect(controller.events.unobserved.isEmpty)
        #expect(controller.message == nil)
        let status = try #require(
            JSONSerialization.jsonObject(with: Data(controller.reply(to: "status").utf8)) as? [String: Any])
        #expect(status["accessibility"] as? Bool == true && status["blockedApps"] as? Int == 2)
        #expect(controller.accessStatus == "Limited to chosen apps")

        allowed = [mail.bundleID]
        controller.scheduleScan(.applications)
        try await wait { controller.blockedApps == [notes] }
        try await wait { controller.events.unobserved == [mail.pid] }

        everyApp = true
        controller.scheduleScan(.applications)
        try await wait { controller.blockedApps.isEmpty }
        #expect(controller.accessScope == .allApps && controller.accessStatus == "Allowed")

        everyApp = false
        controller.scheduleScan(.applications)
        try await wait { controller.blockedApps == [notes] }
        controller.pause()
        #expect(controller.blockedApps.isEmpty)
        try await wait { !controller.busy }
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition())
    }
}
