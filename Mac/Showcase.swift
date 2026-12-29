#if DEBUG
    import AppKit
    import SwiftUI

    /// Frame real app views for the README. Every window comes from the
    /// sample desktop, laid out by the same Blood engine as live mode.
    @MainActor
    enum Showcase {
        private struct Step {
            let keys: [String]
            let text: String
            var hold = 1100
            var panel = false
            let run: @MainActor (Controller) -> Void

            static func press(_ keys: String..., text: String, command: String) -> Step {
                Step(keys: ["⌃", "⌥"] + keys, text: text) { $0.perform(command) }
            }
        }

        private static let tour: [Step] = [
            Step(keys: [], text: "Three windows, already tiled", hold: 1400) { _ in },
            Step(keys: [], text: "Open another and it finds a place", hold: 1400) {
                $0.changePreviewCount(1)
            },
            .press("/", text: "Next layout: Wide", command: "cycle"),
            .press("/", text: "Center", command: "cycle"),
            .press("/", text: "Columns", command: "cycle"),
            .press("/", text: "Rows", command: "cycle"),
            .press("/", text: "Grid", command: "cycle"),
            .press("⇧", "H", text: "Move the window left", command: "move left"),
            .press("⇧", "K", text: "Move it up", command: "move up"),
            .press("Space", text: "Float it", command: "float"),
            .press("Z", text: "Undo", command: "undo"),
            .press("2", text: "Go to workspace 2", command: "workspace 2"),
            Step(keys: ["⌃", "⌥", "P"], text: "Find any window or command", hold: 1800, panel: true) { _ in },
        ]

        static func write(to directory: URL) throws {
            for dark in [false, true] {
                let theme = dark ? "dark" : "light"
                try writeTour(to: directory.appendingPathComponent("demo-" + theme), dark: dark)
            }
            try writeGallery(to: directory)
        }

        private static func writeTour(to directory: URL, dark: Bool) throws {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let controller = try Controller(persistent: false)
            let window = Snapshots.makeWindow(for: controller)
            defer { window.close() }
            var arguments: [String] = []
            for (index, step) in tour.enumerated() {
                step.run(controller)
                let app = try Snapshots.capture(window, dark: dark, width: 1120, height: 630)
                let panel = step.panel ? try capturePanel(controller, dark: dark) : nil
                let name = String(format: "%02d.png", index)
                try save(
                    Stage(app: app, panel: panel, caption: (step.keys, step.text), dark: dark), scale: 1.4,
                    to: directory.appendingPathComponent(name))
                arguments += ["-d", String(step.hold), name]
            }
            try arguments.joined(separator: " ").write(
                to: directory.appendingPathComponent("frames"), atomically: true, encoding: .utf8)
        }

        private static func writeGallery(to directory: URL) throws {
            let controller = try Controller(persistent: false)
            let window = Snapshots.makeWindow(for: controller)
            defer { window.close() }
            func card(_ name: String, dark: Bool, panel: NSBitmapImageRep? = nil) throws {
                let app = try Snapshots.capture(window, dark: dark, width: 1120, height: 630)
                try save(
                    Stage(app: app, panel: panel, caption: nil, dark: dark), scale: 1.2,
                    to: directory.appendingPathComponent(name + ".png"))
            }
            try card("workspace-light", dark: false)
            try card("workspace-dark", dark: true)
            controller.changePreviewCount(1)
            controller.perform("layout grid")
            try card("quick-actions", dark: true, panel: try capturePanel(controller, dark: true))
            let editor = PlanEditor(
                controller: controller, draft: try controller.captureLayout(name: "Writing"))
            try card(
                "saved-layouts", dark: false, panel: try capture(editor, width: 610, height: 510, dark: false))
            controller.resetPreview()
            try controller.selectProfile(.aerospace)
            controller.openSettings(.shortcuts)
            try card("keymaps", dark: true)
            controller.section = .workspace
            try controller.selectProfile(.rectangle)
            controller.resetPreview()
            controller.perform("snap tile-all")
            try card("snapping", dark: false)
        }

        private static func capturePanel(_ controller: Controller, dark: Bool) throws -> NSBitmapImageRep {
            let panel = QuickPanel(controller: controller)
            panel.alphaValue = 0
            panel.orderFront(nil)
            defer { panel.close() }
            return try Snapshots.capture(panel, dark: dark, width: 530, height: 394)
        }

        private static func capture(
            _ view: some View, width: Int, height: Int, dark: Bool
        ) throws -> NSBitmapImageRep {
            let panel = NSPanel(
                contentRect: CGRect(x: 0, y: 0, width: width, height: height),
                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.contentView = NSHostingView(rootView: view)
            panel.alphaValue = 0
            panel.isReleasedWhenClosed = false
            panel.orderFront(nil)
            defer { panel.close() }
            return try Snapshots.capture(panel, dark: dark, width: width, height: height)
        }

        private static func save(_ stage: Stage, scale: CGFloat, to url: URL) throws {
            let renderer = ImageRenderer(content: stage)
            renderer.scale = scale
            guard let image = renderer.cgImage else { throw SettingsError("Cannot draw the stage.") }
            try Snapshots.save(NSBitmapImageRep(cgImage: image), to: url)
        }
    }

    private struct Stage: View {
        let app: NSBitmapImageRep
        let panel: NSBitmapImageRep?
        let caption: (keys: [String], text: String)?
        let dark: Bool

        var body: some View {
            VStack(spacing: 0) {
                picture(app, radius: 12)
                    .overlay(alignment: .topLeading) { lights }
                    .overlay {
                        if let panel {
                            Color.black.opacity(dark ? 0.35 : 0.16)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            picture(panel, radius: 14).shadow(color: .black.opacity(0.4), radius: 30, y: 16)
                        }
                    }
                    .shadow(color: .black.opacity(dark ? 0.5 : 0.32), radius: 28, y: 16)
                    .padding(.top, 48)
                if let caption {
                    HStack(spacing: 7) {
                        ForEach(Array(caption.keys.enumerated()), id: \.offset) { _, key in
                            Text(key).font(.system(size: 21, weight: .semibold))
                                .frame(minWidth: 25).padding(.horizontal, 8).frame(height: 41)
                                .background(.white.opacity(0.2), in: .rect(cornerRadius: 9))
                        }
                        Text(caption.text).font(.system(size: 23, weight: .semibold))
                            .padding(.leading, caption.keys.isEmpty ? 0 : 9)
                    }
                    .foregroundStyle(.white)
                    .frame(height: 98)
                } else {
                    Color.clear.frame(height: 48)
                }
            }
            .padding(.horizontal, 48)
            .background {
                RoundedRectangle(cornerRadius: 26, style: .continuous).fill(
                    LinearGradient(
                        colors: dark
                            ? [tone(0x1C0408), tone(0x620B18), tone(0xB01024)]
                            : [tone(0x8A0C1C), tone(0xC8142C), tone(0xDA303C)],
                        startPoint: .bottomLeading, endPoint: .topTrailing))
            }
        }

        private var lights: some View {
            HStack(spacing: 8) {
                ForEach([0xFF5F57, 0xFEBC2E, 0x28C840], id: \.self) { Circle().fill(tone($0)).frame(width: 12) }
            }
            .frame(height: 12).padding(.leading, 14).padding(.top, 12)
        }

        private func picture(_ rep: NSBitmapImageRep, radius: CGFloat) -> some View {
            let image = NSImage(size: rep.size)
            image.addRepresentation(rep)
            return Image(nsImage: image).resizable().interpolation(.high)
                .frame(width: rep.size.width, height: rep.size.height)
                // Some system controls are translucent. Keep the backdrop out of them.
                .background(dark ? tone(0x1A1A1A) : .white)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }

        private func tone(_ value: Int) -> Color {
            Color(
                .sRGB, red: Double(value >> 16) / 255, green: Double((value >> 8) & 0xFF) / 255,
                blue: Double(value & 0xFF) / 255)
        }
    }
#endif
