import AppKit
import Observation
import ServiceManagement

@MainActor @Observable
final class Controller {
    enum Mode: String { case preview, waiting, live, paused }
    enum Section { case workspace, settings }
    enum SettingsTab { case shortcuts, snapping, rules, general }

    var input = InputProfile()
    var aero: AeroProfile?
    var snapLayer: SnapLayer
    var bindingMode = "main" {
        didSet { if bindingMode != oldValue { modeHints.update(self) } }
    }
    var nativeFocus: UInt64 = 0
    var fullscreen: Set<UInt64> = []
    var engine: Engine
    var labels: [UInt64: WindowLabel] = [:]
    var displays: [Display] = []
    var mode: Mode = .preview
    var settings: ResolvedSettings
    var conflicts: [String] = []
    var secureInput: SecureInput?
    var history = History()
    var busy = false
    /// macOS refused or stopped the tap for trackpad swipes.
    var swipesStopped = false
    var settingsIssue: String?
    /// The file that the issue is about, which need not be the settings file.
    @ObservationIgnored var issueURL: URL?
    var unreadableSettings: Bool { settingsIssue != nil }
    var startsAtLogin = false
    var lockedPreview = false
    private(set) var isPreview = true
    var section: Section = .workspace
    var settingsTab: SettingsTab = .shortcuts
    var message: String?
    var recording: String?
    var editingPlan: WindowPlan?
    var onShow: (() -> Void)?
    var onPalette: (() -> Void)?
    var onOverview: (() -> Void)?
    /// Receives the modifiers of the shortcut that asked, if it was one.
    var onRecentWindows: ((NSEvent.ModifierFlags) -> Void)?
    var onOpenSpace: (() -> Void)?
    var onBorrow: ((NSEvent.ModifierFlags) -> Void)?
    var onTimeline: ((NSEvent.ModifierFlags) -> Void)?
    /// Moves the selection while the timeline is open.
    @ObservationIgnored var stepTimeline: ((Int) -> Bool)?
    @ObservationIgnored var timelineTask: Task<Void, Never>?
    @ObservationIgnored var suggesting: Task<Void, Never>?
    @ObservationIgnored var pressedShortcut: Shortcut?
    var onGrid: (() -> Void)?
    var onSuggestRule: ((AppRule) -> Void)?
    @ObservationIgnored var focusRevision: UInt64 = 0
    var onBinding: ((Shortcut) -> Void)?
    var onChange: (() -> Void)?

    var isLive: Bool { mode == .live }
    var config: Preferences { settings.config }
    var windowName: String { workspaceTitle(engine.page) }
    var currentDisplay: Display? { displays.first { $0.id == engine.currentScreen?.id } }
    var hasCompetitor: Bool {
        ["bobko.aerospace", "org.amethyst.Amethyst", "com.amethyst.Amethyst"].contains {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty
        }
    }

    var access = WindowAccess()
    /// What macOS allowed at the last check, and the running apps it refuses.
    var accessScope = AccessScope.allApps
    var blockedApps: [ApplicationInfo] = []
    @ObservationIgnored var accessChecked: ContinuousClock.Instant?
    var permissionGranted: Bool { access.trusted() }
    var configURL: URL { store.url }

    @ObservationIgnored var desktop: DesktopSource
    @ObservationIgnored let store: SettingsStore
    @ObservationIgnored let server: WindowServer
    @ObservationIgnored let hotkeys = Hotkeys()
    @ObservationIgnored let events = DesktopEvents()
    @ObservationIgnored let edges = EdgeSnapping()
    @ObservationIgnored let gestures = PointerGestures()
    @ObservationIgnored let swipes = TrackpadSwipes()
    @ObservationIgnored let indicator = WorkspaceIndicator()
    @ObservationIgnored let modeHints = ModeHints()
    @ObservationIgnored let outline = FocusOutline()
    @ObservationIgnored let persistent: Bool
    @ObservationIgnored var preview = PreviewDesktop(populated: false)
    /// The latest scan. It waits for its deadline, then for the one before it.
    @ObservationIgnored var refreshTask: Task<Void, Never>?
    @ObservationIgnored var scanDeadline: ContinuousClock.Instant?
    /// The scan that is reading windows. Events must not cancel it, or a
    /// steady stream of them would keep every scan from finishing.
    @ObservationIgnored var scanTask: Task<Void, Never>?
    /// What the next scan has to look at, and what the running one took over.
    @ObservationIgnored var request = ScanRequest.everything
    @ObservationIgnored var reading: ScanRequest?
    @ObservationIgnored var permissionTask: Task<Void, Never>?
    @ObservationIgnored var writeTask: Task<Void, Never>?
    @ObservationIgnored var placingFocus = false
    @ObservationIgnored var shortcutTask: Task<Void, Never>?
    @ObservationIgnored var pendingShortcuts: [Shortcut] = []
    @ObservationIgnored var peek: Peek?
    @ObservationIgnored var arrangements = DisplayArrangements()
    @ObservationIgnored var saveTask: Task<Void, Never>?
    @ObservationIgnored var memoryTask: Task<Void, Never>?
    @ObservationIgnored let memoryURL: URL
    @ObservationIgnored var savedMemory: SessionMemory?
    var habits = Habits()
    @ObservationIgnored let habitsURL: URL
    @ObservationIgnored var habitsTask: Task<Void, Never>?
    @ObservationIgnored var arrivals: [UInt64: Habits.Arrival] = [:]
    /// While macOS quits every app, the layout empties step by step.
    @ObservationIgnored var logoutUntil: ContinuousClock.Instant?
    @ObservationIgnored var expected: [ExpectedWindow] = []
    /// Results of scans that a newer command overtook. Each scan reports
    /// them only once, so keep them for the next one.
    @ObservationIgnored var returnedHomes: [UInt64: CGRect] = [:]
    @ObservationIgnored var draggedFrom: (window: UInt64, frame: CGRect)?
    /// Scans in a row that newer events have made out of date.
    @ObservationIgnored var outdatedScans = 0
    @ObservationIgnored var lostDisplayScans = 0
    @ObservationIgnored var changedSpace = false
    @ObservationIgnored var messageTask: Task<Void, Never>?
    @ObservationIgnored var inCallback = false
    @ObservationIgnored var needsStartup = false
    @ObservationIgnored var profileRevision: Date?
    @ObservationIgnored var inputRevision = SettingsStore.Revision()
    @ObservationIgnored var pointerTask: Task<Void, Never>?
    @ObservationIgnored var shortcutDepth = 0
    @ObservationIgnored var revision: UInt64 = 0
    /// The app in front, and the one that was in front before it.
    @ObservationIgnored var frontPID: pid_t?
    @ObservationIgnored private(set) var shortcutsAreOff = false
    @ObservationIgnored var previousPID: pid_t?
    @ObservationIgnored var returnedFocus: UInt64 = 0
    /// The selected window, once macOS has reported it as focused.
    @ObservationIgnored var confirmedFocus: UInt64 = 0 {
        didSet {
            guard confirmedFocus != oldValue else { return }
            liftFloats()
            outline.update(self)
        }
    }
    @ObservationIgnored var lifting = FloatLifting()
    /// Waits for the apps that a saved layout opens.
    @ObservationIgnored var planTask: Task<Void, Never>?
    @ObservationIgnored var checkedRefusal = false
    @ObservationIgnored var repairTicks = 0
    /// Repairs since the last event or the last one that found any news.
    @ObservationIgnored var quietRepairs = 0
    @ObservationIgnored var lastSeen: [ObservedWindow] = []
    @ObservationIgnored var unlistedPID: pid_t?
    @ObservationIgnored var knownApps: [ApplicationInfo] = []
    @ObservationIgnored var launches: [pid_t: TimeInterval] = [:]
    @ObservationIgnored var installedApps: [InstalledApplication] = []
    @ObservationIgnored var catalogTask: Task<Void, Never>?
    @ObservationIgnored var isDragging = false {
        didSet { if isDragging && !oldValue { outline.update(self) } }
    }
    /// The pointer at the first and the latest frame event of a drag.
    @ObservationIgnored var dragPath: (start: CGPoint, end: CGPoint)?
    var changingValue = false
    @ObservationIgnored var savedConfig: Preferences
    @ObservationIgnored var fileRevision = SettingsStore.Revision()

    init(
        store: SettingsStore = .standard, support: URL = SettingsStore.support, persistent: Bool = true,
        desktop: DesktopSource = .real
    ) throws {
        self.desktop = desktop
        self.store = store
        self.persistent = persistent
        self.memoryURL = support.appendingPathComponent("session.json")
        self.habitsURL = support.appendingPathComponent("habits.json")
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
            issueURL = store.url
        }
        self.snapLayer = SnapLayer(items: [], skipped: [])
        self.settings = initial
        self.savedConfig = initial.config
        self.engine = initial.config.makeEngine()
        self.fileRevision = revision
        self.settingsIssue = loadError
        if persistent {
            do { try loadProfile() } catch {
                if loadError == nil { issueURL = profileFile }
                loadError = loadError ?? error.localizedDescription
                settingsIssue = loadError
            }
        }
        if persistent, let saved = Habits.read(from: habitsURL) { habits = saved }
        if !persistent || loadError != nil {
            // The profile can still be valid when the general settings
            // failed to load. Preserve its precedence over snap bindings.
            snapLayer = try SnapLayer.resolve(input, against: primaryShortcuts)
        }
        try showPreview()
        self.message = loadError ?? aero?.warnings.first
        hotkeys.onBinding = { [weak self] shortcut in self?.receiveShortcut(shortcut) }
        hotkeys.onRelease = { [weak self] shortcut in self?.releaseShortcut(shortcut) }
        events.writes = server.writes
        events.hide = { [weak self] app in self?.handleHide(app) }
        events.space = { [weak self] in self?.changedSpace = true }
        events.logout = { [weak self] in self?.prepareForLogout() }
        events.change = { [weak self] reason in
            self?.scheduleScan(reason)
        }
    }

    func resetPreview() {
        guard isPreview else { return }
        do {
            if lockedPreview { settings = try .defaults() }
            try showPreview()
        } catch { notify(error.localizedDescription) }
    }

    private func showPreview() throws {
        engine = makeEngine()
        preview = PreviewDesktop()
        history = History()
        displays = [PreviewDesktop.display]
        try syncPreview()
    }

    func syncPreview() throws {
        engine.assign([PreviewDesktop.display], pins: aero?.pins ?? [])
        let known = engine.names.count
        var observations = preview.windows.seen.map { source in
            var copy = source
            if let current = engine.tiles.first(where: { $0.id == source.id }), current.floating {
                copy.frame = current.frame
            }
            if Int(copy.route) > known { copy.route = 1 }
            return copy
        }
        try routeNewWindows(
            &observations, in: engine, labels: preview.windows.labels, areas: [PreviewDesktop.display.workArea],
            screens: [PreviewDesktop.display])
        engine.policy.float_new = config.floatNewWindows
        try engine.observe(
            observations, areas: [PreviewDesktop.display.workArea], active: preview.windows.active)
        labels = preview.windows.labels
        history = History()
        onChange?()
    }

    func changePreviewCount(_ delta: Int) {
        guard isPreview else { return }
        if delta > 0 {
            guard engine.tiles.filter({ $0.page == engine.page && !$0.sleeping }).count < 12 else { return }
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
        perform("workspace -- \(engine.key(number))")
    }

    func beginChange() {
        if !changingValue { history.record(engine, "Spacing") }
        changingValue = true
    }

    func endChange() { changingValue = false }

    @discardableResult
    func perform(_ action: String, activate: Bool = false, automatic: Bool = false) -> Bool {
        // The user is still working, so a logout must have been cancelled.
        if !automatic { logoutUntil = nil }
        do {
            try dispatch(action, activate: activate)
            if !automatic { suggestWindows(after: action) }
            return true
        } catch {
            if !activate || (error as? EngineError) != .unavailable { notify(error.localizedDescription) }
            return false
        }
    }

    func dispatch(_ action: String, activate: Bool) throws {
        if try dispatchHostCommand(action, activate: activate) { return }
        if action.split(separator: " ").contains("--fail-if-macos-native-fullscreen"), nativeFocus != 0 {
            throw EngineError.unavailable
        }
        if action.hasPrefix("mode ") {
            let name = action.dropFirst(5)
            try enterMode(String(name.hasPrefix("-- ") ? name.dropFirst(3) : name))
            return
        }
        if action.hasPrefix("profile ") {
            guard let keymap = Keymap(rawValue: String(action.dropFirst(8))) else {
                throw EngineError.invalidCommand
            }
            try selectProfile(keymap)
            return
        }
        if let verb = action.split(separator: " ").first,
            [
                "close", "close-all-windows-but-current", "macos-native-minimize", "macos-native-fullscreen",
                "minimize-display",
            ]
            .contains(String(verb))
        {
            try performNative(action)
            return
        }
        switch action {
        case "new-placement", "capture-layout":
            let plan = action == "new-placement" ? WindowPlan() : try captureLayout(name: "")
            onShow?()
            editingPlan = plan
            return
        case "grid-overlay":
            guard engine.selected != 0 && (isLive || isPreview) else { throw EngineError.unavailable }
            onGrid?()
            return
        case "shortcuts":
            openSettings(.shortcuts)
            onShow?()
            return
        case "palette":
            onPalette?()
            return
        case "overview":
            onOverview?()
            return
        case "recent-windows":
            onRecentWindows?(pressedShortcut.map { Chord.modifiers(of: $0.keys) } ?? [])
            return
        case "timeline":
            guard history.canUndo || history.canRedo else { throw SettingsError("No earlier arrangement yet.") }
            onTimeline?(pressedShortcut.map { Chord.modifiers(of: $0.keys) } ?? [])
            return
        // Without a borrowed window to send back, ask for one to bring here.
        case "borrow" where engine.selectedTile?.loan.page ?? 0 == 0:
            onBorrow?(pressedShortcut.map { Chord.modifiers(of: $0.keys) } ?? [])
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
        let step = action.split(separator: " ")
        if step.first == "undo" || step.first == "redo" {
            // `undo 3` goes back three changes at once.
            guard step.count < 3, let count = step.count == 2 ? Int(step[1]) : 1, count > 0
            else { throw EngineError.invalidCommand }
            var (next, changed) = (old, history)
            for _ in 0..<count {
                guard let state = step[0] == "undo" ? changed.undo(next) : changed.redo(next)
                else { throw EngineError.unavailable }
                next = state
            }
            next = try next.adopting(windowsOf: old)
            input.applyProfileOptions(to: &next)
            (engine, history) = (next, changed)
        } else {
            try engine.execute(action)
            if !changingValue && !action.hasPrefix("raise ") && !action.hasPrefix("focus ") {
                let layout = engine.page == old.page && engine.arrangement != old.arrangement
                history.record(old, layout ? .title(engine.arrangement.title) : .command(action))
            }
        }
        followMonitor(from: old.currentScreen?.id)
        if old.selected != engine.selected || old.page != engine.page {
            focusRevision &+= 1
            callback(aero?.onFocus ?? [])
        }
        captureSettings()
        keepSoloWidth()
        revision &+= 1
        if isLive {
            let changedFocus = old.page != engine.page || old.selected != engine.selected
            apply(focus: activate || changedFocus || action == "zoom" || engine.effective == .accordion)
        }
        rememberSoon()
        onChange?()
    }

    /// What the history calls a change.
    func title(of change: History.Change) -> String {
        let plain: String
        switch change {
        case .title(let title): return title
        case .command(let command):
            plain = command.components(separatedBy: " --window-id").first ?? command
        }
        if let known = (primaryShortcuts + snapLayer.items).first(where: { $0.command == plain }) {
            return known.title
        }
        let words = plain.split(separator: " ")
        return switch words.first {
        case "gap", "margin", "ratio", "smart", "solo-width": "Spacing"
        case "grab": words.dropFirst().first == "resize" ? "Resize" : "Move"
        case "swap", "beside", "place", "move-node-to-workspace": "Move"
        case "group": "Group"
        case "borrow": "Borrow"
        default: "Change"
        }
    }

    /// Keep the first deadline, so a burst of commands causes one write.
    func rememberSoon() {
        guard persistent, isLive, memoryTask == nil else { return }
        memoryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2), tolerance: .seconds(1))
            guard let self, !Task.isCancelled else { return }
            self.memoryTask = nil
            await self.remember()
        }
    }

    /// Save the full layout before the first app quits, and keep it unless
    /// the logout was cancelled.
    func prepareForLogout() {
        guard logoutUntil.map({ $0 < .now }) != false else { return }
        logoutUntil = .now + .seconds(600)
        memoryTask?.cancel()
        memoryTask = nil
        Task { await remember(loggingOut: true) }
    }

    func remember(loggingOut: Bool = false) async {
        guard persistent, !isPreview, !needsStartup, loggingOut || logoutUntil.map({ $0 < .now }) != false
        else { return }
        let (engine, labels, launches, keymap) = (engine, labels, launches, input.keymap)
        let origins = await server.origins()
        let memory = SessionMemory(
            engine: engine, keymap: keymap, labels: labels, originals: origins.frames, launches: launches,
            waiting: origins.waiting)
        guard memory != savedMemory else { return }
        savedMemory = memory
        let url = memoryURL
        await Task.detached(priority: .utility) { try? memory.write(to: url) }.value
    }

    /// An imported keymap brings its own gaps and layouts, which are not
    /// saved. The limit for a lone window belongs to every keymap.
    private func keepSoloWidth() {
        let width = engine.session.solo
        guard width != config.soloWidth else { return }
        do { try editSettings { $0.soloWidth = width } } catch { notify(error.localizedDescription) }
    }

    func start(prompt: Bool = true) {
        guard persistent, !isLive, !busy else { return }
        guard permissionGranted else {
            if prompt { Accessibility.request() }
            waitForPermission()
            return
        }
        permissionTask?.cancel()
        permissionTask = nil
        if isPreview {
            engine = makeEngine()
            labels = [:]
            history = History()
            isPreview = false
            needsStartup = true
            preview = PreviewDesktop(populated: false)
            if let memory = SessionMemory.read(from: memoryURL), memory.keymap == input.keymap.rawValue {
                expected = engine.resume(memory, trees: aero != nil)
            }
            // Return unused profile and preview allocation pages once,
            // before starting the event stream.
            malloc_zone_pressure_relief(nil, 0)
        }
        mode = .live
        revision &+= 1
        frontPID = desktop.frontmost()
        previousPID = nil
        returnedFocus = 0
        events.start()
        refreshAccess()
        trackPointer()
        registerShortcuts()
        scheduleScan(.structure, immediately: true)
        onChange?()
    }

    /// A request is valid only for this running instance. Poll macOS for
    /// the user's decision without opening Settings or changing login items.
    func waitForPermission() {
        guard persistent, !isLive, !busy, mode != .waiting else { return }
        mode = .waiting
        permissionTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1), tolerance: .milliseconds(160)) } catch { return }
                guard let self, !Task.isCancelled, self.mode == .waiting else { return }
                guard self.permissionGranted else { continue }
                if self.hasCompetitor || self.unreadableSettings {
                    self.cancelWaiting()
                    self.notify(self.settingsIssue ?? "Pause the other tiling app before starting Rektile.")
                    return
                }
                self.start(prompt: false)
                return
            }
        }
        onChange?()
    }

    func cancelWaiting() {
        guard mode == .waiting else { return }
        permissionTask?.cancel()
        permissionTask = nil
        mode = isPreview ? .preview : .paused
        onChange?()
    }

    private func stopMonitoring() {
        revision &+= 1
        events.stop()
        edges.stop()
        gestures.stop()
        swipes.stop()
        indicator.stop()
        modeHints.stop()
        outline.stop()
        planTask?.cancel()
        arrivals = [:]
        isDragging = false
        pointerTask?.cancel()
        pointerTask = nil
        hotkeys.stop()
        bindingMode = "main"
        conflicts = []
        secureInput = nil
        request = .everything
        reading = nil
        quietRepairs = 0
        lastSeen = []
        checkedRefusal = false
        unlistedPID = nil
        knownApps = []
        blockedApps = []
        accessChecked = nil
        catalogTask?.cancel()
        catalogTask = nil
        installedApps = []
        permissionTask?.cancel()
        refreshTask?.cancel()
        scanTask?.cancel()
        scanDeadline = nil
        memoryTask?.cancel()
        memoryTask = nil
        writeTask?.cancel()
        placingFocus = false
        cancelPendingShortcuts()
    }

    func pause() {
        guard isLive else { return }
        stopMonitoring()
        busy = true
        mode = .paused
        Task { [weak self] in
            guard let self else { return }
            let errors = await self.server.restore(keepIdentities: true, displays: self.displays)
            self.busy = false
            if !errors.isEmpty { self.notify("Couldn’t restore \(errors.sorted().joined(separator: ", ")).") }
            self.onChange?()
        }
    }

    func shutDown() async {
        stopMonitoring()
        saveTask?.cancel()
        flush()
        await remember()
        if !isPreview { _ = await server.restore(displays: displays) }
    }

    func registerShortcuts() {
        cancelPendingShortcuts()
        guard isLive, recording == nil else { return }
        shortcutsAreOff = frontAppTakesKeys
        guard desktop.registersGlobalKeys, !shortcutsAreOff else {
            hotkeys.stop()
            conflicts = []
            return
        }
        hotkeys.rightOptionTypes = input.rightOptionTypes == true
        conflicts = hotkeys.replace(currentShortcuts)
        if !conflicts.isEmpty { notify("Some shortcuts are in use. Review Shortcuts in Settings.") }
    }

    /// Whether a rule leaves every key to the app in front.
    private var frontAppTakesKeys: Bool {
        guard let pid = frontPID, config.rules.contains(where: { !$0.shortcuts }) else { return false }
        let bundle =
            knownApps.first { $0.pid == pid }?.bundleID
            ?? NSRunningApplication.find(pid)?.bundleIdentifier
        return config.rules.contains { !$0.shortcuts && $0.bundleID == bundle }
    }

    func updateShortcutsForFrontApp() {
        if frontAppTakesKeys != shortcutsAreOff { registerShortcuts() }
    }

    func record(_ action: String?) {
        recording = action
        if action != nil {
            cancelPendingShortcuts()
            hotkeys.stop()
        } else {
            registerShortcuts()
        }
    }

    func refreshLoginStatus() {
        if persistent { startsAtLogin = SMAppService.mainApp.status == .enabled }
    }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            startsAtLogin = SMAppService.mainApp.status == .enabled
            if enabled && !startsAtLogin { SMAppService.openSystemSettingsLoginItems() }
        } catch { notify(error.localizedDescription) }
    }
}
