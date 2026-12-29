import SwiftUI

/// The part of the general settings about moving between workspaces.
struct WorkspaceOptions: View {
    let controller: Controller
    @State private var systemSwipe = false

    var body: some View {
        SettingRow(title: "Swipe between workspaces", note: hint) {
            Picker(
                "Swipe between workspaces",
                selection: Binding(
                    get: { controller.config.swipeFingers }, set: { controller.setSwipeFingers($0) })
            ) {
                Text("Off").tag(0)
                Text("Three fingers").tag(3)
                Text("Four fingers").tag(4)
            }.popUp().fixedSize()
        }
        .help("Goes to the next or previous workspace with windows on the display under the pointer")
        .onAppear(perform: checkSystemSwipe)
        .onChange(of: controller.config.swipeFingers) { checkSystemSwipe() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            checkSystemSwipe()
        }
        Divided {
            SettingRow(title: "Show the workspace name when it changes") {
                Toggle(
                    "Show the workspace name when it changes",
                    isOn: Binding(
                        get: { controller.config.workspaceIndicator }, set: { controller.setIndicator($0) })
                ).labelsHidden()
            }
            .help("Shows the name and the apps for about a second")
        }
        Divided {
            SettingRow(
                title: "Hold a workspace key to peek",
                note: "Release the key to return. A short press switches as usual."
            ) {
                Toggle(
                    "Hold a workspace key to peek",
                    isOn: Binding(
                        get: { controller.config.peekWorkspaces }, set: { controller.setPeek($0) })
                ).labelsHidden()
            }
        }
        Divided {
            SettingRow(
                title: "Remember each set of displays",
                note: "Connect or disconnect a display, and windows return to where they were with that set."
            ) {
                Toggle(
                    "Remember each set of displays",
                    isOn: Binding(
                        get: { controller.config.restoreDisplays }, set: { controller.setRestoreDisplays($0) })
                ).labelsHidden()
            }
        }
    }

    private var hint: String? {
        guard controller.config.swipeFingers > 0 else { return nil }
        if controller.accessScope == .chosenApps {
            return "Swipes need Override System Protections. They don’t work with Choose Apps."
        }
        if controller.swipesStopped {
            return "Swipes aren’t working right now. Pause and resume tiling to try again."
        }
        return systemSwipe
            ? "macOS switches full-screen apps with this swipe too. You can change that in Trackpad settings."
            : nil
    }

    private func checkSystemSwipe() {
        let fingers = controller.config.swipeFingers
        systemSwipe = fingers > 0 && SystemSwipe.uses(fingers: fingers)
    }
}
