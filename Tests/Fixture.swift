// A separate application so integration tests exercise real Accessibility
// IPC. It owns only disposable windows and exits even if the runner dies.
import AppKit

@main
struct Fixture {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let windows = (0..<4).map { index in
            var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
            if index != 3 { style.insert(.resizable) }
            let window = NSWindow(
                contentRect: CGRect(x: 130 + index * 50, y: 180 + index * 36, width: 430, height: 220),
                styleMask: style, backing: .buffered, defer: false)
            if index == 1 { window.minSize = NSSize(width: 400, height: 140) }
            window.isReleasedWhenClosed = false
            window.title = "Raktile test \(index + 1)"
            window.animationBehavior = .none
            window.orderFront(nil)
            return window
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 45) { app.terminate(nil) }
        withExtendedLifetime(windows) { app.run() }
    }
}
