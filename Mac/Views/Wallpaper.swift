import SwiftUI

/// A bundled image keeps the preview private and independent of whatever
/// desktop picture the user has set.
struct Wallpaper: View {
    enum Style: String {
        case sharp = "Sunrise.png"
        /// A small blurred copy, for the frosted windows on top of it.
        case soft = "Sunrise-soft.jpg"
    }
    var style = Style.sharp

    /// The decoded picture takes 6 MB. Keep it only while a window shows it.
    @MainActor private static var loaded: [Style: NSImage] = [:]
    @MainActor private static func picture(_ style: Style) -> NSImage? {
        if let image = loaded[style] { return image }
        loaded[style] = load(style.rawValue)
        return loaded[style]
    }

    @MainActor static func release() { loaded = [:] }

    private static func load(_ name: String) -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: nil) {
            return NSImage(contentsOf: url)
        }
        #if DEBUG
            let source = URL(fileURLWithPath: #filePath)
            let root = source.deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent()
            return NSImage(contentsOf: root.appendingPathComponent("Resources/" + name))
        #else
            return nil
        #endif
    }

    var body: some View {
        GeometryReader { proxy in
            if let image = Self.picture(style) {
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
