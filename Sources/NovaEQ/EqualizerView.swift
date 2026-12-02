import NovaCore
import SwiftUI

/// 10 vertical sliders with the response curve drawn behind them.
struct EqualizerView: View {
    @Binding var bands: [Double]
    private let range = NovaDevice.bandRange

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let colW = geo.size.width / CGFloat(bands.count)
                ZStack {
                    grid(size: geo.size)
                    curve(size: geo.size, colW: colW)
                        .stroke(Color.accentColor.opacity(0.5), style: .init(lineWidth: 2, lineJoin: .round))
                    HStack(spacing: 0) {
                        ForEach(bands.indices, id: \.self) { i in
                            BandSlider(value: $bands[i], range: range)
                                .frame(width: colW)
                        }
                    }
                }
            }
            HStack(spacing: 0) {
                ForEach(NovaDevice.bandFrequencies, id: \.self) { f in
                    Text(f).font(.system(size: 9)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func y(_ v: Double, _ h: CGFloat) -> CGFloat {
        let inset: CGFloat = 8
        let t = (v - range.lowerBound) / (range.upperBound - range.lowerBound)
        return inset + (1 - CGFloat(t)) * (h - 2 * inset)
    }

    private func grid(size: CGSize) -> some View {
        Path { p in
            for db in stride(from: range.lowerBound, through: range.upperBound, by: 5) {
                let yy = y(db, size.height)
                p.move(to: .init(x: 0, y: yy))
                p.addLine(to: .init(x: size.width, y: yy))
            }
        }
        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
    }

    private func curve(size: CGSize, colW: CGFloat) -> Path {
        let pts = bands.enumerated().map { CGPoint(x: colW * (CGFloat($0.offset) + 0.5), y: y($0.element, size.height)) }
        return smoothPath(pts)
    }
}

struct BandSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    @State private var dragging = false
    private let inset: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let usable = h - 2 * inset
            let t = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            let thumbY = inset + (1 - CGFloat(t)) * usable
            let zeroY = inset + usable / 2
            ZStack(alignment: .top) {
                Capsule().fill(Color.primary.opacity(0.12)).frame(width: 4)
                    .padding(.vertical, inset)
                Rectangle().fill(Color.accentColor)
                    .frame(width: 4, height: abs(thumbY - zeroY))
                    .offset(y: min(thumbY, zeroY))
                Circle()
                    .fill(.white)
                    .overlay(Circle().stroke(Color.accentColor, lineWidth: 2))
                    .frame(width: 14, height: 14)
                    .shadow(radius: 1)
                    .offset(y: thumbY - 7)
                if dragging {
                    Text(label)
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 3)
                        .background(RoundedRectangle(cornerRadius: 3).fill(.background))
                        .offset(y: max(thumbY - 24, 0))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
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

/// Anteprima della curva nella lista dei profili
struct MiniCurve: View {
    let bands: [Double]
    var body: some View {
        GeometryReader { geo in
            let step = geo.size.width / CGFloat(max(bands.count - 1, 1))
            let pts = bands.enumerated().map {
                CGPoint(x: CGFloat($0.offset) * step,
                        y: geo.size.height / 2 - CGFloat($0.element / 10) * geo.size.height / 2)
            }
            smoothPath(pts).stroke(Color.secondary, lineWidth: 1.2)
        }
    }
}

/// Catmull-Rom → Bézier per una curva morbida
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
