// Renders AppIcon.iconset from a programmatically drawn macOS-style icon:
// indigo-to-blue gradient squircle with a white traffic chart — translucent
// bars, a rising line and a highlighted end point. Run via
// `swift Scripts/make-icon.swift <output-dir>`.
import AppKit

let outputDir = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : URL(fileURLWithPath: "build")

let masterSize: CGFloat = 1024

func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    NSColor(calibratedRed: red, green: green, blue: blue, alpha: alpha).cgColor
}

func linearGradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: colors as CFArray,
        locations: [0, 1]
    )!
}

func masterIcon() -> NSImage {
    NSImage(size: NSSize(width: masterSize, height: masterSize), flipped: false) { _ in
        guard let context = NSGraphicsContext.current?.cgContext else { return false }

        // Squircle tile: inset from canvas edges, corner radius ~18% of the tile.
        let inset: CGFloat = masterSize * 0.0977
        let tile = CGRect(x: inset, y: inset, width: masterSize - inset * 2, height: masterSize - inset * 2)
        let tilePath = NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.18, yRadius: tile.width * 0.18)

        // Indigo at the top-left into bright blue at the bottom-right.
        context.saveGState()
        tilePath.addClip()
        context.drawLinearGradient(
            linearGradient([rgb(0.23, 0.19, 0.62), rgb(0.10, 0.50, 0.96)]),
            start: CGPoint(x: tile.minX, y: tile.maxY),
            end: CGPoint(x: tile.maxX, y: tile.minY),
            options: []
        )
        // Soft gloss along the top edge.
        context.drawLinearGradient(
            linearGradient([NSColor.white.withAlphaComponent(0.18).cgColor, NSColor.white.withAlphaComponent(0).cgColor]),
            start: CGPoint(x: 0, y: tile.maxY),
            end: CGPoint(x: 0, y: tile.maxY - tile.height * 0.45),
            options: []
        )
        context.restoreGState()

        let left = tile.minX + tile.width * 0.20
        let right = tile.maxX - tile.width * 0.20
        let base = tile.minY + tile.height * 0.24
        let top = tile.minY + tile.height * 0.76

        // Translucent bars behind the line: the volume.
        let barWidth = tile.width * 0.072
        let barHeights: [CGFloat] = [0.30, 0.46, 0.40, 0.58, 0.50, 0.68]
        for (index, height) in barHeights.enumerated() {
            let x = left + CGFloat(index) * (right - left) / CGFloat(barHeights.count - 1) - barWidth / 2
            let bar = CGRect(x: x, y: base, width: barWidth, height: (top - base) * height)
            NSColor.white.withAlphaComponent(0.32).setFill()
            NSBezierPath(roundedRect: bar, xRadius: barWidth * 0.35, yRadius: barWidth * 0.35).fill()
        }

        // The line: a rising trend with one dip, thick enough to read at 16 px.
        func point(_ fx: CGFloat, _ fy: CGFloat) -> CGPoint {
            CGPoint(x: left + (right - left) * fx, y: base + (top - base) * fy)
        }
        let points = [point(0, 0.40), point(0.2, 0.58), point(0.4, 0.66), point(0.6, 0.48), point(0.8, 0.72), point(1, 0.92)]
        let line = CGMutablePath()
        line.move(to: points[0])
        for p in points.dropFirst() { line.addLine(to: p) }
        context.saveGState()
        context.addPath(line)
        context.setStrokeColor(NSColor.white.cgColor)
        context.setLineWidth(masterSize * 0.058)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.strokePath()
        context.restoreGState()

        // The latest value: a white dot in a ring of deeper blue.
        let end = points[points.count - 1]
        let radius = masterSize * 0.040
        context.saveGState()
        context.setFillColor(rgb(0.08, 0.36, 0.86))
        context.fillEllipse(in: CGRect(x: end.x - radius * 1.75, y: end.y - radius * 1.75, width: radius * 3.5, height: radius * 3.5))
        context.setFillColor(NSColor.white.cgColor)
        context.fillEllipse(in: CGRect(x: end.x - radius, y: end.y - radius, width: radius * 2, height: radius * 2))
        context.restoreGState()

        return true
    }
}

func writePNG(_ image: NSImage, px size: Int, to url: URL) {
    let rect = CGRect(x: 0, y: 0, width: size, height: size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: rect)
    NSGraphicsContext.restoreGraphicsState()

    let png = rep.representation(using: .png, properties: [:])!
    try! png.write(to: url)
}

let iconsetDir = outputDir.appendingPathComponent("AppIcon.iconset")
try! FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

let icon = masterIcon()
for size in [16, 32, 128, 256, 512] {
    writePNG(icon, px: size, to: iconsetDir.appendingPathComponent("icon_\(size)x\(size).png"))
    writePNG(icon, px: size * 2, to: iconsetDir.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
print("iconset written to \(iconsetDir.path)")

