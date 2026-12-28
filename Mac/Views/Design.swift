import SwiftUI

enum Ink {
    static let accent = adaptive(0xCA3D24, 0xFF785D)
    static let mark = adaptive(0xE6472A, 0xFF6949)
    static let surface = adaptive(0xFFFFFF, 0x1A1A1A)
    static let sidebar = adaptive(0xF5F5F4, 0x141414)
    static let text = adaptive(0x202020, 0xF4F4F4)
    static let muted = adaptive(0x676767, 0xB3B3B3)
    static let quiet = adaptive(0x777777, 0xA1A1A1)
    static let hover = adaptive(0xEFEFEE, 0x2B2B2B)
    static let selected = adaptive(0xE7E7E5, 0x333333)
    static let input = adaptive(0xF5F5F4, 0x262626)
    static let selectedLayout = adaptive(0xFDEDE8, 0x472B24)
    static let rule = adaptive(0xE8E8E7, 0x343434)
    static let canvas = adaptive(0xEBEBEA, 0x252525)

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
            .padding(.horizontal, 14).frame(height: 32)
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: light
                                ? [Color(white: 0.23), Color(white: 0.11)] : [Color.white, Color(white: 0.88)],
                            startPoint: .top, endPoint: .bottom)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.12), lineWidth: 0.5)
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
                    .background(Ink.input, in: RoundedRectangle(cornerRadius: 4))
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
        self.font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.text)
    }
}
