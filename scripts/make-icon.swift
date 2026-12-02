// Draws the NovaEQ icon (1024×1024 PNG).
// Usage: swift scripts/make-icon.swift <output.png>
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.dropFirst().first ?? "icon.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

// macOS-style squircle: 824 px, centered, with a shadow
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
rgb(0x1A1033).setFill()
shape.fill()
ctx.restoreGState()

// Background: night purple → blue gradient
ctx.saveGState()
shape.addClip()
NSGradient(colors: [rgb(0x2B1A5E), rgb(0x1B2F7A), rgb(0x0E4C8C)],
           atLocations: [0, 0.55, 1], colorSpace: .sRGB)!
    .draw(in: tile, angle: -60)

// Soft glow behind the headphones
let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                      colors: [rgb(0x7C5CFF, 0.6).cgColor, rgb(0x7C5CFF, 0.2).cgColor, rgb(0x7C5CFF, 0).cgColor] as CFArray,
                      locations: [0, 0.5, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 620), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 620), endRadius: 380, options: [])

// Equalizer bars at the bottom, cyan → pink gradient
let bars: [CGFloat] = [0.35, 0.55, 0.8, 0.6, 0.4, 0.5, 0.75, 0.95, 0.65, 0.45]
let barW: CGFloat = 38, gap: CGFloat = 22
let totalW = CGFloat(bars.count) * barW + CGFloat(bars.count - 1) * gap
let baseY: CGFloat = 190, maxH: CGFloat = 230
for (i, h) in bars.enumerated() {
    let x = (size - totalW) / 2 + CGFloat(i) * (barW + gap)
    let r = CGRect(x: x, y: baseY, width: barW, height: maxH * h)
    let bar = NSBezierPath(roundedRect: r, xRadius: barW / 2, yRadius: barW / 2)
    ctx.saveGState()
    bar.addClip()
    NSGradient(colors: [rgb(0x22D3EE), rgb(0xA78BFA), rgb(0xF472B6)])!
        .draw(in: CGRect(x: r.minX, y: baseY, width: barW, height: maxH), angle: 90)
    ctx.restoreGState()
}

// White headphones (SF Symbol) with a light shadow
let config = NSImage.SymbolConfiguration(pointSize: 400, weight: .semibold)
    .applying(.init(paletteColors: [.white]))
if let symbol = NSImage(systemSymbolName: "headphones", accessibilityDescription: nil)?
    .withSymbolConfiguration(config) {
    let s = symbol.size
    let scale = 470 / max(s.width, s.height)
    let w = s.width * scale, h = s.height * scale
    let rect = CGRect(x: (size - w) / 2, y: 395, width: w, height: h)
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 24, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    symbol.draw(in: rect)
}

// Glossy highlight at the top
ctx.setShadow(offset: .zero, blur: 0, color: nil)
NSGradient(colors: [NSColor.white.withAlphaComponent(0.16), NSColor.white.withAlphaComponent(0)])!
    .draw(in: CGRect(x: tile.minX, y: tile.midY, width: tile.width, height: tile.height / 2), angle: -90)
ctx.restoreGState()

// Thin border
rgb(0xFFFFFF, 0.12).setStroke()
shape.lineWidth = 3
shape.stroke()

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("Icona salvata in \(out)")
