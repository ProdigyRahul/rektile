import SwiftUI

/// A layout in miniature, with as many panes as there are windows.
struct LayoutGlyph: View {
    let layout: Arrangement
    var count: Int?

    var body: some View {
        Canvas { context, size in
            let panes = Self.panes(layout, count: min(count ?? layout.sample, 4), in: size)
            let radius = max(1, size.width * 0.06)
            for (index, pane) in panes.enumerated() {
                var copy = context
                copy.opacity = index == 0 ? 1 : 0.5
                copy.fill(Path(roundedRect: pane, cornerRadius: radius, style: .continuous), with: .foreground)
            }
        }
        .accessibilityHidden(true)
    }

    /// The first pane is the main one.
    static func panes(_ layout: Arrangement, count: Int, in size: CGSize) -> [CGRect] {
        let gap = max(1.5, size.width * 0.055)
        let all = CGRect(origin: .zero, size: size)
        guard count > 1 else { return [all] }
        switch layout {
        case .tall:
            let main = all.divided(atDistance: size.width * 0.54, from: .minXEdge).slice
            let side = CGRect(
                x: main.maxX + gap, y: 0, width: size.width - main.maxX - gap, height: size.height)
            return [main] + even(count - 1, in: side, across: false, gap: gap)
        case .wide:
            let main = all.divided(atDistance: (size.height - gap) / 2, from: .minYEdge).slice
            let below = CGRect(
                x: 0, y: main.maxY + gap, width: size.width, height: size.height - main.maxY - gap)
            return [main] + even(count - 1, in: below, across: true, gap: gap)
        case .center:
            if count == 2 { return panes(.tall, count: 2, in: size) }
            let width = size.width * 0.46
            let side = (size.width - width) / 2 - gap
            let middle = 1 + count / 2
            let right = CGRect(x: size.width - side, y: 0, width: side, height: size.height)
            let left = CGRect(x: 0, y: 0, width: side, height: size.height)
            return [CGRect(x: side + gap, y: 0, width: width, height: size.height)]
                + even(middle - 1, in: right, across: false, gap: gap)
                + even(count - middle, in: left, across: false, gap: gap)
        case .columns: return even(count, in: all, across: true, gap: gap)
        case .rows: return even(count, in: all, across: false, gap: gap)
        case .grid:
            if count == 2 { return even(2, in: all, across: true, gap: gap) }
            return even(2, in: all, across: false, gap: gap).enumerated().flatMap { index, row in
                even(index == 0 ? 2 : count - 2, in: row, across: true, gap: gap)
            }
        case .split:
            var rest = all
            var panes: [CGRect] = []
            for index in 0..<(count - 1) {
                let halves = even(2, in: rest, across: index % 2 == 0, gap: gap)
                panes.append(halves[0])
                rest = halves[1]
            }
            return panes + [rest]
        case .accordion:
            let edge = size.width * 0.12
            let trailing = CGRect(x: size.width - edge, y: 0, width: edge, height: size.height)
            if count == 2 {
                return [CGRect(x: 0, y: 0, width: size.width - edge - gap, height: size.height), trailing]
            }
            return [
                CGRect(x: edge + gap, y: 0, width: size.width - 2 * (edge + gap), height: size.height),
                CGRect(x: 0, y: 0, width: edge, height: size.height), trailing,
            ]
        }
    }

    private static func even(_ count: Int, in area: CGRect, across: Bool, gap: CGFloat) -> [CGRect] {
        let length = ((across ? area.width : area.height) - gap * CGFloat(count - 1)) / CGFloat(count)
        return (0..<count).map { index in
            let offset = CGFloat(index) * (length + gap)
            return across
                ? CGRect(x: area.minX + offset, y: area.minY, width: length, height: area.height)
                : CGRect(x: area.minX, y: area.minY + offset, width: area.width, height: length)
        }
    }
}

extension Arrangement {
    fileprivate var sample: Int { self == .grid || self == .split ? 4 : 3 }
}

struct LayoutChooser: View {
    let controller: Controller

    var body: some View {
        let engine = controller.engine
        ToolBar {
            ForEach(Arrangement.allCases) { layout in
                ToolButton(
                    title: layout.title, selected: engine.arrangement == layout, hint: layout.hint
                ) {
                    controller.perform("layout \(layout.name)")
                } glyph: {
                    LayoutGlyph(layout: layout).frame(width: 27)
                }
            }
        }
    }
}
