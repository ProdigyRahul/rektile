import AppKit

// Produce all ten macOS iconset sizes from the same vector geometry.
func drawIcon(_ pixels: Int) throws -> Data {
    guard
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
        let context = NSGraphicsContext(bitmapImageRep: bitmap)
    else { throw CocoaError(.fileWriteUnknown) }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = context
    let scale = CGFloat(pixels) / 1024
    context.cgContext.scaleBy(x: scale, y: scale)

    func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
        NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1)
    }

    let outer = NSBezierPath(
        roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
        xRadius: 188, yRadius: 188)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowBlurRadius = 23 * scale
    shadow.shadowOffset = CGSize(width: 0, height: -10 * scale)
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
    shadow.set()
    color(198, 48, 18).setFill()
    outer.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(colors: [color(185, 45, 20), color(238, 66, 32), color(255, 126, 70)])?
        .draw(in: outer, angle: 63)
    NSColor.white.withAlphaComponent(0.32).setStroke()
    outer.lineWidth = 4
    outer.stroke()

    let panes: [(NSRect, NSColor)] = [
        (NSRect(x: 232, y: 245, width: 286, height: 534), color(255, 250, 243)),
        (NSRect(x: 555, y: 530, width: 237, height: 249), color(255, 233, 207)),
        (NSRect(x: 555, y: 245, width: 237, height: 249), color(255, 207, 169)),
    ]
    for (frame, fill) in panes {
        let lower = NSBezierPath(roundedRect: frame.offsetBy(dx: 0, dy: -12), xRadius: 56, yRadius: 56)
        NSColor.black.withAlphaComponent(0.16).setFill()
        lower.fill()
        let pane = NSBezierPath(roundedRect: frame, xRadius: 56, yRadius: 56)
        NSGradient(starting: fill, ending: .white)?.draw(in: pane, angle: 84)
        NSColor.white.withAlphaComponent(0.7).setStroke()
        pane.lineWidth = 3
        pane.stroke()
    }
    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    return data
}

let destination = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let suffix = scale == 1 ? "" : "@2x"
        try drawIcon(size * scale).write(
            to: destination.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
