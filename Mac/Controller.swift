import AppKit
import Observation
import ServiceManagement

@MainActor @Observable
final class Controller {
    enum Mode: String { case preview, waiting, live, paused }
    enum Section { case workspace, settings }
    enum SettingsTab { case shortcuts, rules, general }

    var engine: Engine
    var labels: [UInt64: WindowLabel] = [:]
    var displays: [Display] = []
    var mode: Mode = .preview
    var settings: ResolvedSettings
    var conflicts: [String] = []
    var history = History()
    var busy = false
    var settingsIssue: String?
    var unreadableSettings: Bool { settingsIssue != nil }
    var startsAtLogin = SMAppService.mainApp.status == .enabled
    var lockedPreview = false
    private(set) var isPreview = true
    var section: Section = .workspace
    var settingsTab: SettingsTab = .shortcuts
    var message: String?
    var recording: String?
    var onShow: (() -> Void)?
    var onPalette: (() -> Void)?
    var onChange: (() -> Void)?

    var isLive: Bool { mode == .live }
    var config: Preferences { settings.config }
    var windowName: String { config.name(for: engine.page) }
    var currentDisplay: Display? { displays.first { $0.id == engine.currentScreen?.id } }
    var hasCompetitor: Bool {
        ["bobko.aerospace", "org.amethyst.Amethyst", "com.amethyst.Amethyst"].contains {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty
        }
    }

    var permissionGranted: Bool { Accessibility.trusted }
    var configURL: URL { store.url }

    @ObservationIgnored let desktop: DesktopSource
    @ObservationIgnored let store: SettingsStore
    @ObservationIgnored let server: WindowServer
    @ObservationIgnored let hotkeys = Hotkeys()
    @ObservationIgnored let events = DesktopEvents()
    @ObservationIgnored let persistent: Bool
    @ObservationIgnored var preview = PreviewDesktop()
    @ObservationIgnored var refreshTask: Task<Void, Never>?
    @ObservationIgnored var permissionTask: Task<Void, Never>?
    @ObservationIgnored var writeTask: Task<Void, Never>?
    @ObservationIgnored var saveTask: Task<Void, Never>?
    @ObservationIgnored var messageTask: Task<Void, Never>?
    @ObservationIgnored var revision: UInt64 = 0
    @ObservationIgnored var suppressFocusUntil: TimeInterval = 0
    @ObservationIgnored var wantsFocus = false
    @ObservationIgnored var isDragging = false
    var changingValue = false
    @ObservationIgnored var savedConfig: Preferences
    @ObservationIgnored var fileRevision = SettingsStore.Revision()

    init(
        store: SettingsStore = .standard, support: URL = SettingsStore.support, persistent: Bool = true,
        desktop: DesktopSource = .init()
    ) throws {
        self.desktop = desktop
        self.store = store
        self.persistent = persistent
        self.server = WindowServer(
            journal: RecoveryJournal(url: support.appendingPathComponent("recovery.json")))
        var loadError: String?
        let initial: ResolvedSettings
        var revision = SettingsStore.Revision()
        do {
            if persistent { revision = try store.read() }
            initial = try revision.resolve()
        } catch {
            initial = try .defaults()
            loadError = error.localizedDescription
        }
        self.settings = initial
        self.savedConfig = initial.config
        self.engine = initial.config.makeEngine()
        self.fileRevision = revision
        self.settingsIssue = loadError
        try showPreview()
        self.message = loadError
        hotkeys.onCommand = { [weak self] action in self?.perform(action, activate: true) }
        events.change = { [weak self] reason in self?.scheduleScan(reason) }
    }

    func resetPreview() {
        guard isPreview else { return }
        do {
            if lockedPreview { settings = try .defaults() }
            try showPreview()
        } catch { notify(error.localizedDescription) }
    }

    private func showPreview() throws {
        engine = config.makeEngine()
        preview = PreviewDesktop()
        history = History()
        displays = [PreviewDesktop.display]
        try syncPreview()
    }

    private func syncPreview() throws {
        try engine.observe(
            preview.windows.seen, areas: [PreviewDesktop.display.workArea], active: preview.windows.active)
        labels = preview.windows.labels
        history = History()
        onChange?()
    }

    func changePreviewCount(_ delta: Int) {
        guard isPreview else { return }
        if delta > 0 {
            guard engine.visibleTiles.count < 12 else { return }
            preview.add(to: engine.page)
        } else {
            guard engine.selected > 0 else { return }
            preview.remove(engine.selected)
        }
        do { try syncPreview() } catch { notify(error.localizedDescription) }
    }

    func notify(_ text: String) {
        messageTask?.cancel()
        message = text
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { self?.message = nil }
        }
    }

    func openSettings(_ tab: SettingsTab) {
        section = .settings
        settingsTab = tab
    }

    func selectWorkspace(_ number: UInt64) {
        section = .workspace
        perform("workspace \(number)")
    }

    func beginChange() {
        if !changingValue { history.record(engine) }
        changingValue = true
    }

    func endChange() { changingValue = false }

    @discardableResult
    func perform(_ action: String, activate: Bool = false) -> Bool {
        do {
            try dispatch(action, activate: activate)
            return true
        } catch {
            if !activate || (error as? EngineError) != .unavailable { notify(error.localizedDescription) }
            return false
        }
    }

    func dispatch(_ action: String, activate: Bool) throws {
        switch action {
        case "palette":
            onPalette?()
            return
        case "show":
            onShow?()
            return
        case "reload":
            try reload()
            return
        case "pause":
            guard isLive else { throw EngineError.unavailable }
            pause()
            return
        case "resume":
            guard mode == .paused, permissionGranted else { throw EngineError.unavailable }
            start()
            return
        default: break
        }
        guard !busy else { throw SettingsError("Finishing the previous change.") }
        let old = engine
        if action == "undo" {
            guard let previous = history.undo(old) else { throw EngineError.unavailable }
            engine = previous
        } else if action == "redo" {
            guard let next = history.redo(old) else { throw EngineError.unavailable }
            engine = next
        } else {
            try engine.execute(action)
            if !changingValue && !action.hasPrefix("raise ") && !action.hasPrefix("focus ") {
                history.record(old)
            }
        }
        captureSettings()
        revision &+= 1
        if isLive { apply(focus: activate || action == "zoom" || engine.effective == .accordion) }
        onChange?()
    }

    func start() {
        guard persistent, !isLive, !busy else { return }
        guard permissionGranted else {
            mode = .waiting
            Accessibility.request()
            permissionTask?.cancel()
            permissionTask = Task { [weak self] in
                while !Task.isCancelled, let self, self.mode == .waiting {
                    try? await Task.sleep(for: .seconds(1))
                    if !Task.isCancelled && self.permissionGranted {
                        self.start()
                        break
                    }
                }
            }
            onChange?()
            return
        }
        permissionTask?.cancel()
        if isPreview {
            engine = config.makeEngine()
            labels = [:]
            history = History()
            isPreview = false
        }
        mode = .live
        revision &+= 1
        events.start()
        registerShortcuts()
        scheduleScan(.structure, immediately: true)
        onChange?()
    }

    func cancelWaiting() {
        permissionTask?.cancel()
        mode = isPreview ? .preview : .paused
        onChange?()
    }

    private func stopMonitoring() {
        revision &+= 1
        events.stop()
        hotkeys.stop()
        conflicts = []
        wantsFocus = false
        permissionTask?.cancel()
        refreshTask?.cancel()
        writeTask?.cancel()
    }

    func pause() {
        guard isLive else { return }
        stopMonitoring()
        busy = true
        mode = .paused
        Task { [weak self] in
            guard let self else { return }
            let errors = await self.server.restore(keepIdentities: true)
            self.busy = false
            if !errors.isEmpty { self.notify("Couldn’t restore \(errors.sorted().joined(separator: ", ")).") }
            self.onChange?()
        }
    }

    func shutDown() async {
        stopMonitoring()
        saveTask?.cancel()
        flush()
        if !isPreview { _ = await server.restore() }
    }

    func registerShortcuts() {
        guard isLive, recording == nil else { return }
        conflicts = hotkeys.replace(settings.shortcuts)
        if !conflicts.isEmpty { notify("Some shortcuts are in use. Review Shortcuts in Settings.") }
    }

    func record(_ action: String?) {
        recording = action
        if action != nil { hotkeys.stop() } else { registerShortcuts() }
    }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            startsAtLogin = SMAppService.mainApp.status == .enabled
            if enabled && !startsAtLogin { SMAppService.openSystemSettingsLoginItems() }
        } catch { notify(error.localizedDescription) }
    }
}
