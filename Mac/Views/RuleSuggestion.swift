import AppKit
import SwiftUI

/// Asks once whether a correction that keeps coming back should be a rule.
struct RuleQuestion: View {
    let rule: AppRule
    let text: String
    let answer: (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            ApplicationIcon(label: WindowLabel(id: 0, name: "", bundleID: rule.bundleID, pid: 0), size: 28)
            Text(text).font(.system(size: 14, weight: .semibold)).lineLimit(1)
            HStack(spacing: 6) {
                Button {
                    answer(false)
                } label: {
                    Text("No").font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 12).frame(height: 30)
                }
                .buttonStyle(QuietButton(radius: 8))
                Button("Always") { answer(true) }.buttonStyle(PrimaryButton())
            }
            .padding(.leading, 6)
        }
        .padding(.leading, 16).padding(.trailing, 11).frame(height: 52)
        .foregroundStyle(Ink.text)
        .background(Ink.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .fixedSize()
    }
}

/// The question lies low on the display, takes clicks but never the
/// keyboard, and leaves by itself. App rules keeps it for later.
@MainActor
final class RuleSuggestion {
    static let time: Duration = .seconds(12)

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    private(set) var panel: NSPanel?
    private var hiding: Task<Void, Never>?
    private let alpha: CGFloat

    init(alpha: CGFloat = 1) { self.alpha = alpha }

    func show(_ rule: AppRule, for owner: Controller, time: Duration = time) {
        stop()
        let view = NSHostingView(
            rootView: RuleQuestion(rule: rule, text: owner.question(for: rule)) {
                [weak self, weak owner] accepted in
                self?.stop()
                accepted ? owner?.acceptRule(rule) : owner?.declineRule(rule)
            })
        view.sizingOptions = [.intrinsicContentSize]
        let panel = Panel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Suggested rule"
        panel.isReleasedWhenClosed = false
        panel.alphaValue = alpha
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentView = view
        let size = view.fittingSize
        let area = owner.currentScreen?.visibleFrame ?? .zero
        panel.setFrame(
            CGRect(
                x: (area.midX - size.width / 2).rounded(), y: (area.minY + area.height * 0.12).rounded(),
                width: size.width, height: size.height), display: true)
        self.panel = panel
        panel.orderFrontRegardless()
        hiding = Task { [weak self] in
            repeat {
                try? await Task.sleep(for: time)
                // Somebody is about to answer.
            } while !Task.isCancelled && panel.frame.contains(NSEvent.mouseLocation)
            if !Task.isCancelled { self?.stop() }
        }
    }

    func stop() {
        hiding?.cancel()
        hiding = nil
        panel?.orderOut(nil)
        panel = nil
    }
}
