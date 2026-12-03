#!/usr/bin/env swift
// Draws DeskState's app icon (a white line desk on frosted glass) and writes
// Resources/AppIcon.icns. Run from the repository root:
//
//   swift scripts/make-icon.swift            writes Resources/AppIcon.icns
//   swift scripts/make-icon.swift --preview  also writes build/icon-preview.png (1024 px)
//
// Drawing happens in a 1024 × 1024 space with y pointing down, following Apple's macOS icon grid
// (an 824 pt rounded square centred on the canvas).
import AppKit

// MARK: Helpers

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

extension CGContext {
    func fill(_ path: CGPath, _ color: CGColor) {
        addPath(path)
        setFillColor(color)
        fillPath()
    }

    /// Fills `path` with a top-to-bottom gradient across `rect`.
    func fill(_ path: CGPath, gradient colors: [CGColor], over rect: CGRect) {
        saveGState()
        addPath(path)
        clip()
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
        drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
        restoreGState()
    }

    /// Runs `body` with a soft drop shadow. Shadow offsets ignore the flipped transform, so a
    /// negative height casts the shadow downwards.
    func withShadow(blur: CGFloat, offset: CGFloat, alpha: CGFloat, _ body: () -> Void) {
        saveGState()
        setShadow(offset: CGSize(width: 0, height: -offset), blur: blur, color: rgb(0x000000, alpha))
        body()
        restoreGState()
    }
}

// MARK: Artwork

func drawIcon(_ ctx: CGContext) {
    // Background: a see-through frosted-glass tile with a light edge and a soft top highlight.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = rounded(tile, 185)
    ctx.withShadow(blur: 24, offset: 10, alpha: 0.25) { ctx.fill(tilePath, rgb(0x0B0D18, 0.30)) }
    ctx.fill(tilePath, gradient: [rgb(0x2A2E40, 0.42), rgb(0x0B0D18, 0.58)], over: tile)
    ctx.fill(tilePath, gradient: [rgb(0xFFFFFF, 0.20), rgb(0xFFFFFF, 0)], over: CGRect(x: 100, y: 100, width: 824, height: 420))
    ctx.saveGState()
    ctx.addPath(rounded(tile.insetBy(dx: 2, dy: 2), 183))
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.35))
    ctx.setLineWidth(4)
    ctx.strokePath()
    ctx.restoreGState()

    // The desk, in white lines: a top, a leg on the left, a two-drawer cabinet on the right.
    let line: CGFloat = 30
    let top = CGRect(x: 214, y: 376, width: 596, height: 64)
    let legX: CGFloat = 268
    let cabinet = CGRect(x: 584, y: top.maxY, width: 172, height: 220)
    let floor = cabinet.maxY

    let desk = CGMutablePath()
    desk.addPath(rounded(top, 22))
    desk.move(to: CGPoint(x: legX, y: top.maxY))
    desk.addLine(to: CGPoint(x: legX, y: floor))
    desk.addRect(cabinet)
    desk.move(to: CGPoint(x: cabinet.minX, y: cabinet.midY))
    desk.addLine(to: CGPoint(x: cabinet.maxX, y: cabinet.midY))
    for y in [cabinet.minY + cabinet.height * 0.25, cabinet.minY + cabinet.height * 0.75] {
        desk.move(to: CGPoint(x: cabinet.midX - 26, y: y))
        desk.addLine(to: CGPoint(x: cabinet.midX + 26, y: y))
    }

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 16, color: rgb(0x000000, 0.30))
    ctx.addPath(desk)
    ctx.setStrokeColor(rgb(0xFFFFFF))
    ctx.setLineWidth(line)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()
}

// MARK: Output

func render(size: Int) -> Data {
    let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    let scale = CGFloat(size) / 1024
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: scale, y: -scale)
    ctx.interpolationQuality = .high
    drawIcon(ctx)
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

let fileManager = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("DeskState-\(UUID().uuidString).iconset")
try fileManager.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? fileManager.removeItem(at: iconset) }

for points in [16, 32, 128, 256, 512] {
    try render(size: points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try render(size: points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
print("✓ Wrote Resources/AppIcon.icns")

if CommandLine.arguments.contains("--preview") {
    try fileManager.createDirectory(atPath: "build", withIntermediateDirectories: true)
    try render(size: 1024).write(to: URL(fileURLWithPath: "build/icon-preview.png"))
    try render(size: 64).write(to: URL(fileURLWithPath: "build/icon-preview-64.png"))
    print("✓ Wrote build/icon-preview.png")
}
