import NovaCore
import SwiftUI

/// 10-band equalizer drawn like a chart: dB axis, dashed grid, response curve
/// with a gradient fill, and a draggable handle on every band.
struct EqualizerView: View {
    @Binding var bands: [Double]
    private let range = NovaDevice.bandRange
    private let inset: CGFloat = 7
    private let axisWidth: CGFloat = 22

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 0) {
                GeometryReader { geo in
                    ForEach([10.0, 0, -10], id: \.self) { db in
                        Text(verbatim: db > 0 ? "+10" : db < 0 ? "−10" : "0")
                            .font(.system(size: 8).monospacedDigit())
                            .foregroundStyle(.tertiary)
                            .position(x: axisWidth / 2 - 2, y: y(db, geo.size.height))
                    }
                }
                .frame(width: axisWidth)

                GeometryReader { geo in
                    let colW = geo.size.width / CGFloat(bands.count)
                    let pts = bands.enumerated().map {
                        CGPoint(x: colW * (CGFloat($0.offset) + 0.5), y: y($0.element, geo.size.height))
                    }
                    let zeroY = y(0, geo.size.height)
                    ZStack {
                        grid(geo.size)
                        area(pts, zeroY)
                            .fill(LinearGradient(colors: [Color.accentColor.opacity(0.35), Color.accentColor.opacity(0.06)],
                                                 startPoint: .top, endPoint: .bottom))
                        smoothPath(pts)
                            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                        HStack(spacing: 0) {
                            ForEach(bands.indices, id: \.self) { i in
                                BandSlider(value: $bands[i], range: range, inset: inset)
                                    .frame(width: colW)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 0) {
                Color.clear.frame(width: axisWidth)
                ForEach(NovaDevice.bandFrequencies, id: \.self) { f in
                    Text(verbatim: f)
                        .font(.system(size: 8.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 11)
        }
    }

    private func y(_ v: Double, _ h: CGFloat) -> CGFloat {
        let t = (v - range.lowerBound) / (range.upperBound - range.lowerBound)
        return inset + (1 - CGFloat(t)) * (h - 2 * inset)
    }

    private func grid(_ size: CGSize) -> some View {
        ZStack {
            Path { p in
                for db in [10.0, 5, -5, -10] {
                    p.move(to: CGPoint(x: 0, y: y(db, size.height)))
                    p.addLine(to: CGPoint(x: size.width, y: y(db, size.height)))
                }
            }
            .stroke(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
            Path { p in
                p.move(to: CGPoint(x: 0, y: y(0, size.height)))
                p.addLine(to: CGPoint(x: size.width, y: y(0, size.height)))
            }
            .stroke(Color.primary.opacity(0.22), lineWidth: 1)
        }
    }

    /// Area between the curve and the 0 dB line
    private func area(_ pts: [CGPoint], _ zeroY: CGFloat) -> Path {
        var p = smoothPath(pts)
        guard let first = pts.first, let last = pts.last else { return p }
        p.addLine(to: CGPoint(x: last.x, y: zeroY))
        p.addLine(to: CGPoint(x: first.x, y: zeroY))
        p.closeSubpath()
        return p
    }
}

struct BandSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let inset: CGFloat
    @State private var dragging = false
    @State private var hovering = false

    var body: some View {
        GeometryReader { geo in
            let usable = geo.size.height - 2 * inset
            let t = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            let thumbY = inset + (1 - CGFloat(t)) * usable
            ZStack(alignment: .top) {
                Rectangle()
                    .fill(Color.primary.opacity(hovering || dragging ? 0.14 : 0.06))
                    .frame(width: 1)
                    .padding(.vertical, inset)
                Circle()
                    .fill(Color.accentColor)
                    .overlay(Circle().stroke(.white, lineWidth: 1.5))
                    .frame(width: dragging ? 12 : 10, height: dragging ? 12 : 10)
                    .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                    .offset(y: thumbY - (dragging ? 6 : 5))
                if dragging {
                    Text(verbatim: label)
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(.background).shadow(radius: 1))
                        .offset(y: max(thumbY - 24, 0))
                        .fixedSize()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        dragging = true
                        let t = 1 - Double((g.location.y - inset) / usable)
                        let raw = range.lowerBound + t * (range.upperBound - range.lowerBound)
                        let snapped = (raw / NovaDevice.bandStep).rounded() * NovaDevice.bandStep
                        value = min(max(snapped, range.lowerBound), range.upperBound)
                    }
                    .onEnded { _ in dragging = false }
            )
            .simultaneousGesture(TapGesture(count: 2).onEnded { value = 0 })
            .help(Text("\(label) dB · double-click to reset"))
        }
    }

    private var label: String {
        (value > 0 ? "+" : "") + String(format: value == value.rounded() ? "%.0f" : "%.1f", value)
    }
}

/// Curve preview in the profile list
struct MiniCurve: View {
    let bands: [Double]
    var body: some View {
        GeometryReader { geo in
            let step = geo.size.width / CGFloat(max(bands.count - 1, 1))
            let pts = bands.enumerated().map {
                CGPoint(x: CGFloat($0.offset) * step,
                        y: geo.size.height / 2 - CGFloat($0.element / 10) * geo.size.height / 2)
            }
            smoothPath(pts).stroke(Color.secondary, lineWidth: 1.1)
        }
    }
}

/// Catmull-Rom → Bézier for a smooth curve
func smoothPath(_ pts: [CGPoint]) -> Path {
    Path { p in
        guard pts.count > 1 else { return }
        p.move(to: pts[0])
        for i in 0..<(pts.count - 1) {
            let p0 = pts[max(i - 1, 0)], p1 = pts[i], p2 = pts[i + 1], p3 = pts[min(i + 2, pts.count - 1)]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            p.addCurve(to: p2, control1: c1, control2: c2)
        }
    }
}
