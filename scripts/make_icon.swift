import AppKit
import Foundation

let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("Resources/AppIcon.iconset", isDirectory: true)
let icns = root.appendingPathComponent("Resources/AppIcon.icns")

try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let targets: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func roundedPath(_ rect: NSRect, radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}

func capsulePath(_ rect: NSRect) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
}

func drawIcon(size: Int) throws -> Data {
    guard let rep = NSBitmapImageRep(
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
    ) else {
        throw NSError(domain: "Icon", code: 1)
    }

    rep.size = NSSize(width: size, height: size)
    guard let context = NSGraphicsContext(bitmapImageRep: rep) else {
        throw NSError(domain: "Icon", code: 2)
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.cgContext.setShouldAntialias(true)
    context.cgContext.clear(CGRect(x: 0, y: 0, width: size, height: size))

    let s = CGFloat(size)
    let background = NSRect(x: 0.08 * s, y: 0.08 * s, width: 0.84 * s, height: 0.84 * s)
    let backgroundPath = roundedPath(background, radius: 0.21 * s)

    let backgroundShadow = NSShadow()
    backgroundShadow.shadowBlurRadius = 0.045 * s
    backgroundShadow.shadowOffset = NSSize(width: 0, height: -0.018 * s)
    backgroundShadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
    backgroundShadow.set()

    let bgGradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.13, green: 0.15, blue: 0.22, alpha: 1),
        NSColor(calibratedRed: 0.04, green: 0.06, blue: 0.10, alpha: 1)
    ])
    bgGradient?.draw(in: backgroundPath, angle: -90)

    NSGraphicsContext.current?.saveGraphicsState()
    backgroundPath.addClip()
    let glow = NSBezierPath(ovalIn: NSRect(x: -0.06 * s, y: 0.48 * s, width: 1.08 * s, height: 0.52 * s))
    NSColor.white.withAlphaComponent(0.08).setFill()
    glow.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    NSGraphicsContext.current?.saveGraphicsState()
    let transform = NSAffineTransform()
    transform.translateX(by: 0.5 * s, yBy: 0.5 * s)
    transform.rotate(byDegrees: -12)
    transform.translateX(by: -0.5 * s, yBy: -0.5 * s)
    transform.concat()

    let pill = NSRect(x: 0.16 * s, y: 0.38 * s, width: 0.68 * s, height: 0.27 * s)
    let pillPath = capsulePath(pill)

    let pillShadow = NSShadow()
    pillShadow.shadowBlurRadius = 0.035 * s
    pillShadow.shadowOffset = NSSize(width: 0.018 * s, height: -0.028 * s)
    pillShadow.shadowColor = NSColor.black.withAlphaComponent(0.34)
    pillShadow.set()

    let pillGradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.38, green: 0.74, blue: 1.00, alpha: 1),
        NSColor(calibratedRed: 0.16, green: 0.48, blue: 0.98, alpha: 1),
        NSColor(calibratedRed: 0.36, green: 0.25, blue: 0.82, alpha: 1)
    ])
    pillGradient?.draw(in: pillPath, angle: -90)

    NSGraphicsContext.current?.saveGraphicsState()
    pillPath.addClip()

    let highlight = NSRect(x: pill.minX + 0.08 * s, y: pill.midY + 0.042 * s, width: pill.width - 0.16 * s, height: 0.045 * s)
    let highlightPath = capsulePath(highlight)
    NSColor.white.withAlphaComponent(0.42).setFill()
    highlightPath.fill()

    let label = "MB" as NSString
    let font = NSFont.systemFont(ofSize: 0.17 * s, weight: .heavy)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.white.withAlphaComponent(0.94)
    ]
    let textSize = label.size(withAttributes: attrs)
    label.draw(
        at: NSPoint(x: pill.midX - textSize.width / 2, y: pill.midY - textSize.height / 2 + 0.01 * s),
        withAttributes: attrs
    )

    NSGraphicsContext.current?.restoreGraphicsState()

    NSColor.white.withAlphaComponent(0.45).setStroke()
    pillPath.lineWidth = max(1, 0.012 * s)
    pillPath.stroke()

    NSGraphicsContext.current?.restoreGraphicsState()
    NSGraphicsContext.restoreGraphicsState()

    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "Icon", code: 3)
    }
    return data
}

for (name, size) in targets {
    let data = try drawIcon(size: size)
    try data.write(to: iconset.appendingPathComponent(name), options: .atomic)
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", icns.path]
try process.run()
process.waitUntilExit()

if process.terminationStatus != 0 {
    throw NSError(domain: "Icon", code: Int(process.terminationStatus))
}
