import SwiftUI

/// A bundled image keeps the preview private and independent of whatever
/// desktop picture the user has set.
struct Wallpaper: View {
    /// The decoded picture takes 6 MB. Keep it only while a window shows it.
    @MainActor private static var loaded: NSImage?
    @MainActor private static var picture: NSImage? {
        if loaded == nil { loaded = load() }
        return loaded
    }

    @MainActor static func release() { loaded = nil }

    private static func load() -> NSImage? {
        if let url = Bundle.main.url(forResource: "Sunrise", withExtension: "png") {
            return NSImage(contentsOf: url)
        }
        #if DEBUG
            let source = URL(fileURLWithPath: #filePath)
            let root = source.deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent()
            return NSImage(contentsOf: root.appendingPathComponent("Resources/Sunrise.png"))
        #else
            return nil
        #endif
    }

    var body: some View {
        GeometryReader { proxy in
            if let image = Self.picture {
                Image(nsImage: image)
                    .resizable().interpolation(.high).scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            } else {
                Ink.canvas
            }
        }.accessibilityHidden(true)
    }
}
