import SwiftUI

struct PlanEditor: View {
    let controller: Controller
    @State var draft: WindowPlan
    @State private var index = 0
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss
    @FocusState private var naming: Bool

    private var bundles: [String] {
        let current = controller.labels.values.map(\.bundleID)
        return Set(current + draft.targets.map(\.bundle)).filter { !$0.isEmpty }
            .sorted { appName($0).localizedStandardCompare(appName($1)) == .orderedAscending }
    }

    private func appName(_ bundle: String) -> String {
        if bundle.isEmpty { return "Focused window" }
        return controller.labels.values.first { $0.bundleID == bundle }?.name
            ?? InstalledApplication.name(of: bundle)
    }

    private func commit(_ save: Bool) {
        do {
            if save {
                try controller.savePlan(draft)
            } else {
                var once = draft
                if once.name.trimmingCharacters(in: .whitespaces).isEmpty { once.name = "Temporary placement" }
                try controller.applyPlan(once, activate: true)
                controller.section = .workspace
            }
            dismiss()
        } catch { self.error = error.localizedDescription }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(draft.targets.count == 1 ? "Window placement" : "Window layout")
                    .font(.system(size: 20, weight: .semibold))
                Spacer()
                Text(draft.targets.count == 1 ? "1 window" : "\(draft.targets.count) windows").foregroundStyle(
                    Ink.muted
                ).font(.system(size: 12))
            }
            TextField("Name this placement or layout", text: $draft.name)
                .focused($naming).textFieldStyle(.roundedBorder).controlSize(.large)
            HStack(alignment: .top, spacing: 22) {
                VStack(alignment: .leading, spacing: 10) {
                    PlanDiagram(controller: controller, plan: draft, selected: index)
                    HStack {
                        Text("Windows").sectionTitle()
                        Spacer()
                        Menu {
                            Button("Add visible windows") { mergeVisible() }
                            Divider()
                            ForEach(bundles, id: \.self) { bundle in
                                Button(appName(bundle)) { add(bundle) }
                            }
                            Divider()
                            Button("Other app…") {
                                if let bundle = InstalledApplication.choose(prompt: "Add") { add(bundle) }
                            }
                        } label: {
                            Image(systemName: "plus").frame(width: 18)
                        }
                        .fixedSize().menuIndicator(.hidden).menuStyle(.borderlessButton)
                        .accessibilityLabel("Add window")
                        .disabled(draft.targets.count >= 128)
                        SymbolButton(symbol: "minus", title: "Remove window", size: 20) {
                            let previous = index
                            index = max(0, previous - 1)
                            draft.targets.remove(at: previous)
                        }.disabled(draft.targets.count == 1)
                    }
                    ScrollViewReader { reader in
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(draft.targets.indices, id: \.self) { position in
                                    let entry = draft.targets[position]
                                    Button {
                                        index = position
                                    } label: {
                                        HStack {
                                            if !entry.bundle.isEmpty {
                                                ApplicationIcon(
                                                    label: .init(
                                                        id: 0, name: appName(entry.bundle),
                                                        bundleID: entry.bundle, pid: 0), size: 18)
                                            } else {
                                                Image(systemName: "macwindow")
                                            }
                                            Text(appName(entry.bundle)).lineLimit(1)
                                            Spacer()
                                            if entry.number > 1 {
                                                Text("#\(entry.number)").foregroundStyle(Ink.muted)
                                            }
                                        }.padding(.horizontal, 8).frame(height: 29)
                                    }.buttonStyle(QuietButton(selected: position == index)).id(position)
                                }
                            }
                        }
                        .onChange(of: index) { _, next in reader.scrollTo(next) }
                    }.frame(height: 95)
                }.frame(width: 252)
                VStack(alignment: .leading, spacing: 13) {
                    if draft.targets.indices.contains(index) {
                        EntryForm(
                            entry: $draft.targets[index], bundles: bundles,
                            allowCurrent: draft.targets.count == 1,
                            screens: controller.engine.screens.count, appName: appName
                        )
                        .id(index)
                    }
                }.frame(width: 288)
            }
            if let error {
                Text(error).foregroundStyle(Ink.accent).fixedSize(horizontal: false, vertical: true)
            }
            Hairline()
            HStack {
                Button("Apply once") { commit(false) }.disabled(controller.mode == .paused)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { commit(true) }.buttonStyle(PrimaryButton()).keyboardShortcut(.defaultAction)
                    .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24).frame(width: 610)
        .background(Ink.surface).foregroundStyle(Ink.text).font(.system(size: 13))
        .onAppear { naming = true }
        .onChange(of: draft) { _, _ in error = nil }
    }

    private func add(_ bundle: String) {
        let used = Set(draft.targets.filter { $0.bundle == bundle }.map(\.number))
        let number = (1...1024).first { !used.contains($0) } ?? 1
        let target = PlanEntry(bundle: bundle, number: number)
        if draft.targets.count == 1 && draft.targets[0].bundle.isEmpty {
            draft.targets[0].bundle = bundle
        } else {
            draft.targets.append(target)
            index = draft.targets.count - 1
        }
    }

    private func mergeVisible() {
        do {
            let visible = try controller.captureLayout(name: draft.name)
            var targets = draft.targets.filter { !$0.bundle.isEmpty }
            for item in visible.targets {
                if let i = targets.firstIndex(where: { $0.bundle == item.bundle && $0.number == item.number }) {
                    targets[i] = item
                } else {
                    targets.append(item)
                }
            }
            guard targets.count <= 128 else { throw EngineError.capacity }
            index = 0
            draft.targets = targets
        } catch { self.error = error.localizedDescription }
    }
}

private struct EntryForm: View {
    @Binding var entry: PlanEntry
    let bundles: [String]
    let allowCurrent: Bool
    let screens: Int
    let appName: (String) -> String

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
            GridRow {
                Text("App")
                Picker("App", selection: $entry.bundle) {
                    if allowCurrent { Text("Focused window").tag("") }
                    ForEach(bundles, id: \.self) { Text(appName($0)).tag($0) }
                }.popUp().frame(maxWidth: .infinity)
            }
            GridRow {
                Text("Window")
                Stepper("\(entry.number)", value: $entry.number, in: 1...1024)
                    .disabled(entry.bundle.isEmpty)
            }
            GridRow {
                Text("Display")
                Picker("Display", selection: $entry.display) {
                    Text("Current").tag(0)
                    ForEach(1...max(1, max(screens, entry.display)), id: \.self) {
                        Text("Display \($0)").tag($0)
                    }
                }.popUp().frame(maxWidth: .infinity)
            }
            GridRow {
                Text("Anchor")
                Picker("Anchor", selection: $entry.placement.anchor) {
                    ForEach(PlacementSpec.Anchor.allCases, id: \.self) { Text($0.label).tag($0) }
                }.popUp().frame(maxWidth: .infinity)
            }
            GridRow {
                Text("Size")
                HStack {
                    TextField("Width", text: $entry.placement.width).accessibilityLabel("Width")
                    Text("×").foregroundStyle(Ink.muted)
                    TextField("Height", text: $entry.placement.height).accessibilityLabel("Height")
                }
            }
            GridRow {
                Text("Offset")
                HStack {
                    TextField("X", text: $entry.placement.x).accessibilityLabel("Horizontal offset")
                    Text(",").foregroundStyle(Ink.muted)
                    TextField("Y", text: $entry.placement.y).accessibilityLabel("Vertical offset")
                }
            }
        }.textFieldStyle(.roundedBorder)
        Text(
            "Use points or percentages. Type “keep” for the current width or height. Negative offsets move the window left or up."
        )
        .font(.system(size: 12)).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
    }
}

private struct PlanDiagram: View {
    let controller: Controller
    let plan: WindowPlan
    let selected: Int

    var body: some View {
        let engine = controller.engine
        let number = plan.targets.indices.contains(selected) ? plan.targets[selected].display : 0
        let screens = engine.screensFromLeft
        let area =
            (screens.indices.contains(number - 1) ? screens[number - 1] : engine.currentScreen)?.area
            ?? Frame(PreviewDesktop.display.usable)
        let original = engine.selectedTile?.frame ?? area
        // The same picture of a display as on the workspace page.
        let scale = min(Self.size.width / CGFloat(area.w), Self.size.height / CGFloat(area.h))
        let canvas = CGSize(width: CGFloat(area.w) * scale, height: CGFloat(area.h) * scale)
        ZStack(alignment: .topLeading) {
            Wallpaper(style: .soft)
            ForEach(plan.targets.indices, id: \.self) { position in
                let entry = plan.targets[position]
                if entry.display == number || entry.display == 0,
                    let frame = entry.placement.frame(in: area, original: original)
                {
                    let box = CGRect(
                        x: CGFloat(frame.x - area.x) * scale, y: CGFloat(frame.y - area.y) * scale,
                        width: max(1, CGFloat(frame.w) * scale), height: max(1, CGFloat(frame.h) * scale))
                    MapTile(
                        label: label(entry.bundle), frame: box,
                        canvas: canvas, selected: position == selected, floating: false, isTarget: false,
                        zoomed: false
                    )
                    .frame(width: box.width, height: box.height)
                    .offset(x: box.minX, y: box.minY)
                    .zIndex(position == selected ? 1 : 0)
                }
            }
        }
        .frame(width: canvas.width, height: canvas.height)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .frame(width: Self.size.width, height: Self.size.height)
        .accessibilityElement(children: .ignore).accessibilityLabel("Placement preview")
    }

    private func label(_ bundle: String) -> WindowLabel? {
        if bundle.isEmpty { return nil }
        return controller.labels.values.first { $0.bundleID == bundle }
            ?? WindowLabel(id: 0, name: InstalledApplication.name(of: bundle), bundleID: bundle, pid: 0)
    }

    private static let size = CGSize(width: 252, height: 145)
}
