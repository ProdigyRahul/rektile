// A separate application so integration tests exercise real Accessibility
// IPC. It owns only disposable windows and exits even if the runner dies.
import AppKit

@main
struct Fixture {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let pair = CommandLine.arguments.contains("--pair")
        func makeWindow(_ index: Int) -> NSWindow {
            var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
            if index >= 0 { style.insert(index == 3 ? .utilityWindow : .resizable) }
            let window = (index == 3 ? NSPanel.self : NSWindow.self).init(
                contentRect: CGRect(x: 130 + index * 50, y: 180 + index * 36, width: 430, height: 220),
                styleMask: style, backing: .buffered, defer: false)
            if index == 1 && !pair { window.minSize = NSSize(width: 400, height: 140) }
            window.isReleasedWhenClosed = false
            (window as? NSPanel)?.hidesOnDeactivate = false
            window.tabbingMode = .disallowed
            if index == 0 { window.collectionBehavior = .fullScreenPrimary }
            window.animationBehavior = .none
            window.orderFront(nil)
            return window
        }

        var windows = (0..<(pair ? 2 : 4)).map(makeWindow)
        if CommandLine.arguments.contains("--select-first") { windows[0].makeKeyAndOrderFront(nil) }
        var tab: NSWindow?
        var dialog: NSWindow?
        let input = DispatchSource.makeReadSource(fileDescriptor: STDIN_FILENO, queue: .main)
        input.setEventHandler {
            var byte: UInt8 = 0
            guard read(STDIN_FILENO, &byte, 1) == 1 else {
                input.cancel()
                return
            }
            switch byte {
            case 43: windows.append(makeWindow(windows.count))  // +
            case 45 where windows.count > 4: windows.removeLast().close()  // -
            case 49...57: Thread.sleep(forTimeInterval: Double(byte - 48) / 10)  // 1–9: hang for 0.1–0.9 s
            case 99: windows[0].close()  // c
            case 102: windows[0].toggleFullScreen(nil)  // f
            case 116:  // t
                tab = makeWindow(windows.count)
                windows[0].tabbingMode = .preferred
                tab?.tabbingMode = .preferred
                windows[0].addTabbedWindow(tab!, ordered: .above)
                windows[0].tabGroup?.selectedWindow = tab
            case 100: dialog = makeWindow(-1)  // d: a fixed size
            case 68: dialog?.close()  // D
            case 104: windows[0].beginSheet(makeWindow(windows.count))  // h
            case 115:  // s
                let group = windows[0].tabGroup
                group?.selectedWindow = group?.selectedWindow === tab ? windows[0] : tab
            case 109: windows[0].miniaturize(nil)  // m
            case 117: windows[0].deminiaturize(nil)  // u
            default: break
            }
        }
        input.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + (pair ? 90 : 45)) { app.terminate(nil) }
        withExtendedLifetime(input) { app.run() }
    }
}
