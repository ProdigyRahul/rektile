import SwiftUI

struct LayoutGlyph: View {
    let layout: Arrangement

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let gap = max(1.5, w * 0.055)
            let radius = max(1, w * 0.06)
            let half = (h - gap) / 2
            let side = (w - gap) / 2
            func pane(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, opacity: Double = 1) {
                let rect = CGRect(x: x, y: y, width: width, height: height)
                let path = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
                var copy = context
                copy.opacity = opacity
                copy.fill(path, with: .foreground)
            }
            switch layout {
            case .tall:
                pane(0, 0, w * 0.54, h)
                pane(w * 0.54 + gap, 0, w * 0.46 - gap, half, opacity: 0.56)
                pane(w * 0.54 + gap, half + gap, w * 0.46 - gap, half, opacity: 0.56)
            case .wide:
                pane(0, 0, w, half)
                pane(0, half + gap, side, half, opacity: 0.56)
                pane(side + gap, half + gap, side, half, opacity: 0.56)
            case .columns:
                let column = (w - 2 * gap) / 3
                for i in 0..<3 { pane(CGFloat(i) * (column + gap), 0, column, h, opacity: i == 0 ? 1 : 0.56) }
            case .rows:
                let row = (h - 2 * gap) / 3
                for i in 0..<3 { pane(0, CGFloat(i) * (row + gap), w, row, opacity: i == 0 ? 1 : 0.56) }
            case .grid:
                for i in 0..<4 {
                    pane(
                        CGFloat(i % 2) * (side + gap), CGFloat(i / 2) * (half + gap),
                        side, half, opacity: i == 0 ? 1 : 0.56)
                }
            case .split:
                pane(0, 0, side, h)
                pane(side + gap, 0, side, half, opacity: 0.56)
                pane(side + gap, half + gap, (side - gap) / 2, half, opacity: 0.56)
                pane(w - (side - gap) / 2, half + gap, (side - gap) / 2, half, opacity: 0.56)
            case .accordion:
                let edge = w * 0.12
                pane(0, 0, edge, h, opacity: 0.56)
                pane(edge + gap, 0, w - 2 * (edge + gap), h)
                pane(w - edge, 0, edge, h, opacity: 0.56)
            }
        }
        .accessibilityHidden(true)
    }
}

struct LayoutChooser: View {
    let controller: Controller

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Arrangement.allCases) { layout in
                LayoutChoice(layout: layout, selected: controller.engine.arrangement == layout) {
                    controller.perform("layout \(layout.name)")
                }
            }
        }
    }
}

private struct LayoutChoice: View {
    let layout: Arrangement
    let selected: Bool
    let choose: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 9) {
                LayoutGlyph(layout: layout)
                    .foregroundStyle(selected ? Ink.mark : Ink.muted)
                    .frame(width: 36, height: 24)
                Text(layout.title).font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(selected ? Ink.accent : Ink.text)
            }
            .frame(maxWidth: .infinity).frame(height: 78)
            .background(
                selected ? Ink.selectedLayout : (hovered ? Ink.hover : Ink.input),
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(layout.hint)
    }
}
