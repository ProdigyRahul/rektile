import AppKit

/// Something drawn over the desktop that never takes the keyboard. Clicks go
/// through it unless its owner wants them.
class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Tests and pictures use an alpha of 0, so nothing flashes on the screen.
    init(_ title: String, level: Level, behavior: CollectionBehavior, alpha: CGFloat = 1) {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.title = title
        self.level = level
        collectionBehavior = behavior
        alphaValue = alpha
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        animationBehavior = .none
    }
}
