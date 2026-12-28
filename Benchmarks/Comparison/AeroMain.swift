import AppBundle
import AppKit

@main
struct IsolatedHost {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do { try await startMeasurement() } catch { exit(80) }
        }
        app.run()
    }
}
