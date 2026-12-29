import SwiftUI

enum Ink {
    static let accent = adaptive(0xB01024, 0xFF5461)
    static let mark = adaptive(0xC8142C, 0xF03A4C)
    static let surface = adaptive(0xFFFFFF, 0x1A1A1A)
    static let sidebar = adaptive(0xF5F5F4, 0x141414)
    static let text = adaptive(0x202020, 0xF4F4F4)
    static let muted = adaptive(0x676767, 0xB3B3B3)
    static let quiet = adaptive(0x777777, 0xA1A1A1)
    static let hover = adaptive(0xEFEFEE, 0x2B2B2B)
    static let selected = adaptive(0xE7E7E5, 0x333333)
    static let input = adaptive(0xF5F5F4, 0x262626)
    static let rule = adaptive(0xE8E8E7, 0x343434)
    static let canvas = adaptive(0xEBEBEA, 0x252525)
    /// Behind the miniature displays, one step away from the window.
    static let stage = adaptive(0xF3F3F2, 0x101010)
    static let card = adaptive(0xF7F7F6, 0x222222)
    static let key = adaptive(0xEAEAE9, 0x343434)

    static func adaptive(_ light: Int, _ dark: Int) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let n = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
                return NSColor(
                    srgbRed: CGFloat(n >> 16) / 255, green: CGFloat((n >> 8) & 0xFF) / 255,
                    blue: CGFloat(n & 0xFF) / 255, alpha: 1)
            })
    }
}

struct Brand: View {
    var body: some View {
        HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 2.8).fill(Ink.mark)
            VStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 2.8).fill(Ink.mark)
                RoundedRectangle(cornerRadius: 2.8).fill(Ink.mark)
            }
        }
        .aspectRatio(1.1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Compact desktop sizes mirror the small and default controls in the
/// Coss component kit, adapted to native keyboard and pointer semantics.
struct QuietButton: ButtonStyle {
    var selected = false
    var radius: CGFloat = 7
    func makeBody(configuration: Configuration) -> some View {
        Surface(configuration: configuration, selected: selected, radius: radius)
    }

    private struct Surface: View {
        let configuration: ButtonStyleConfiguration
        let selected: Bool
        let radius: CGFloat
        @Environment(\.isEnabled) private var enabled
        @State private var hovered = false

        var body: some View {
            configuration.label.contentShape(Rectangle())
                .background(
                    (configuration.isPressed || selected
                        ? Ink.selected : (hovered && enabled ? Ink.hover : Color.clear)),
                    in: RoundedRectangle(cornerRadius: radius, style: .continuous)
                )
                .opacity(enabled ? 1 : 0.37)
                .onHover { hovered = $0 }
        }
    }
}

struct PrimaryButton: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        let light = colorScheme == .light
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(light ? Color.white : .black)
            .padding(.horizontal, 13).frame(height: 30)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: light
                                ? [Color(white: 0.23), Color(white: 0.11)] : [Color.white, Color(white: 0.88)],
                            startPoint: .top, endPoint: .bottom)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.12), lineWidth: 0.5)
                    )
                    .shadow(color: .black.opacity(0.12), radius: 1.4, y: 1)
            }
            .opacity(!enabled ? 0.45 : (configuration.isPressed ? 0.74 : 1))
    }
}

struct SymbolButton: View {
    let symbol: String
    let title: String
    var size: CGFloat = 28
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: size, height: size)
                .foregroundStyle(Ink.muted)
        }
        .buttonStyle(QuietButton())
        .accessibilityLabel(title)
        .help(title)
    }
}

struct Keycaps: View {
    let keys: String
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(Chord.labels(keys).enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 4).frame(minWidth: 20, minHeight: 20)
                    .foregroundStyle(Ink.muted)
                    .background(Ink.key, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(keys)
    }
}

struct ApplicationIcon: View {
    let label: WindowLabel?
    let size: CGFloat

    var body: some View {
        Group {
            if let icon = label?.icon {
                Image(nsImage: icon).resizable().interpolation(.high)
            } else {
                Image(systemName: "macwindow").resizable().scaledToFit()
                    .foregroundStyle(Ink.muted).padding(size * 0.13)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(Ink.rule).frame(height: 1) }
}

extension View {
    func sectionTitle() -> some View {
        self.font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.text)
    }

    func pageTitle() -> some View {
        self.font(.system(size: 17, weight: .semibold)).lineLimit(1)
    }

    /// Related rows share one quiet surface instead of a line per row.
    func card() -> some View {
        self.background(Ink.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// A titled set of settings. Rows stay narrow, so a label and its control
/// can be read together.
struct SettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).sectionTitle().padding(.leading, 14)
            VStack(spacing: 0) { content }.card()
        }
    }
}

struct SettingRow<Control: View>: View {
    let title: String
    var note: String?
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fixedSize(horizontal: false, vertical: true)
                if let note {
                    Text(note).font(.system(size: 12)).foregroundStyle(Ink.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.horizontal, 14).padding(.vertical, 9).frame(minHeight: 44)
    }
}

/// Puts a line above every row but the first.
struct Divided<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Hairline().padding(.leading, 14)
            content
        }
    }
}

/// One choice of the toolbar under the displays.
struct ToolButton<Glyph: View>: View {
    let title: String
    var selected = false
    var hint: String?
    let action: () -> Void
    @ViewBuilder let glyph: Glyph

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                glyph.frame(height: 18).foregroundStyle(selected ? Ink.mark : Ink.muted)
                Text(title).font(.system(size: 11, weight: .medium)).lineLimit(1)
                    .foregroundStyle(selected ? Ink.text : Ink.muted)
            }
            .frame(minWidth: 50).padding(.horizontal, 3).frame(height: 50)
        }
        .buttonStyle(QuietButton(selected: selected, radius: 9))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(hint ?? title)
    }
}

/// The outer corners follow the buttons: their radius plus the padding.
struct ToolBar<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 2) { content }
            .padding(4)
            .background {
                RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Ink.surface)
                    .shadow(color: .black.opacity(0.07), radius: 4, y: 1.5)
            }
    }
}

/// Only the switch is small. The size would otherwise pass on to the menus and
/// buttons around it.
struct SmallSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration).toggleStyle(.switch).controlSize(.small).tint(Ink.mark)
    }
}

extension Picker {
    /// A pop-up button beside its own label.
    func popUp() -> some View { labelsHidden().modifier(FollowsAppearance()) }
}

extension Menu {
    /// A pop-up button with a title of its own.
    func popUp() -> some View { modifier(FollowsAppearance()) }
}

/// SwiftUI pop-up buttons keep the appearance they were created with. When
/// macOS turns from dark to light, their white text would stay on white.
private struct FollowsAppearance: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    /// The stack keeps the identity to itself. Two alternatives with the
    /// same identity would crash `ViewThatFits`.
    func body(content: Content) -> some View { ZStack { content.id(scheme) } }
}

/// A page that scrolls under its title. The scroll bar stands in the margin
/// of the window, so the cards keep their width with and without one.
struct ScrollingPage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { page in
            ScrollView {
                content.frame(width: page.size.width, alignment: .leading)
                    .padding(.leading, 2).padding(.bottom, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Two points for the shadow of a button at the left edge.
            .scrollBounceBehavior(.basedOnSize).frame(width: page.size.width + 21).offset(x: -2)
        }
    }
}

struct SearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(Ink.muted)
            TextField(prompt, text: $text).textFieldStyle(.plain)
            if !text.isEmpty {
                SymbolButton(symbol: "xmark.circle.fill", title: "Clear search", size: 20) { text = "" }
            }
        }
        .padding(.horizontal, 10).frame(width: 220, height: 30)
        .background(Ink.input, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
