// Builds the README / website images from panel snapshots taken with
// `NovaEQ --demo --window [--settings] --snapshot <file>`.
// Usage: swift scripts/make-screenshots.swift <overview.png> <settings.png> <icon.png> <out dir>
import AppKit

let args = CommandLine.arguments
let overview = NSImage(contentsOfFile: args[1])!, settings = NSImage(contentsOfFile: args[2])!
let icon = NSImage(contentsOfFile: args[3])!
let out = URL(fileURLWithPath: args[4])

func save(_ size: NSSize, _ name: String, draw: () -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
}

/// The panel as macOS shows it: dark rounded card, hairline border, soft shadow
func drawPanel(_ img: NSImage, in rect: NSRect, radius: CGFloat) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
    shadow.shadowBlurRadius = radius * 1.6
    shadow.shadowOffset = NSSize(width: 0, height: -radius * 0.5)
    shadow.set()
    let card = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSColor(calibratedRed: 0.13, green: 0.13, blue: 0.145, alpha: 1).setFill()
    card.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    card.addClip()
    img.draw(in: rect)
    NSGraphicsContext.restoreGraphicsState()
    NSColor.white.withAlphaComponent(0.12).setStroke()
    card.lineWidth = max(1, radius / 12)
    card.stroke()
}

func background(_ size: NSSize) {
    NSGradient(colors: [NSColor(calibratedRed: 0.16, green: 0.08, blue: 0.32, alpha: 1),
                        NSColor(calibratedRed: 0.08, green: 0.22, blue: 0.55, alpha: 1)])!
        .draw(in: NSRect(origin: .zero, size: size), angle: -35)
}

// Single panels with transparent margins (for the README and the website)
for (img, name) in [(overview, "overview.png"), (settings, "settings.png")] {
    let s = img.representations[0]
    let w = CGFloat(s.pixelsWide), h = CGFloat(s.pixelsHigh), m: CGFloat = 60
    save(NSSize(width: w + 2 * m, height: h + 2 * m), name) {
        drawPanel(img, in: NSRect(x: m, y: m, width: w, height: h), radius: 20)
    }
}

// Social preview / Open Graph image, 1280×640
save(NSSize(width: 1280, height: 640), "social-preview.png") {
    background(NSSize(width: 1280, height: 640))
    icon.draw(in: NSRect(x: 80, y: 360, width: 150, height: 150))
    func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ alpha: CGFloat, _ y: CGFloat) {
        NSAttributedString(string: s, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor.white.withAlphaComponent(alpha),
        ]).draw(at: NSPoint(x: 84, y: y))
    }
    text("NovaEQ", 76, .bold, 1, 255)
    text("Equalizer for the Arctis Nova Pro", 34, .semibold, 0.95, 205)
    text("Wireless — on your Mac", 34, .semibold, 0.95, 162)
    text("EQ profiles · ANC · sidetone · battery · free & open source", 21, .regular, 0.7, 100)
    // panel peeking in from the right, cropped at the bottom
    let s = overview.representations[0]
    let w: CGFloat = 400, h = w * CGFloat(s.pixelsHigh) / CGFloat(s.pixelsWide)
    drawPanel(overview, in: NSRect(x: 800, y: 640 - 50 - h, width: w, height: h), radius: 14)
}
print("images written to \(out.path)")
