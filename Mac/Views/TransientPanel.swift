import AppKit

/// Takes the keyboard without activating Rektile, so the app in front stays
/// in front, and leaves as soon as the user turns to anything else.
@MainActor
class TransientPanel: NSPanel {
    var onDismiss: (() -> Void)?
    /// A panel that is drawn unseen must not take the keyboard from anyone.
    override var canBecomeKey: Bool { alphaValue > 0 }
    override var canBecomeMain: Bool { false }

    init(title: String, size: CGSize) {
        super.init(
            contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        self.title = title
        isOpaque = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    }

    /// Returns whether the panel used the key. Shift may be down.
    func handle(_ event: NSEvent) -> Bool { false }

    override func sendEvent(_ event: NSEvent) {
        // The keys belong to the input method while it composes a word.
        let composing = (firstResponder as? NSTextView)?.hasMarkedText() == true
        if event.type == .keyDown && !composing
            && event.modifierFlags.isDisjoint(with: [.control, .command, .option]) && handle(event)
        {
            return
        }
        super.sendEvent(event)
    }

    override func orderOut(_ sender: Any?) {
        let dismiss = onDismiss
        onDismiss = nil
        super.orderOut(sender)
        dismiss?()
    }

    override func resignKey() {
        super.resignKey()
        if isVisible { orderOut(nil) }
    }
}

extension Controller {
    /// The screen with the active workspace.
    var currentScreen: NSScreen? {
        NSScreen.screens.first {
            let number = $0.deviceDescription[.init("NSScreenNumber")] as? NSNumber
            return number?.uint32Value == currentDisplay?.screenNumber
        } ?? NSScreen.main
    }
}
