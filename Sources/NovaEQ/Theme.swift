import NovaCore
import SwiftUI

/// Small, dense building blocks in the spirit of menu bar monitoring apps:
/// thin section titles, label ··· value rows, compact bars and history charts.
enum Theme {
    static let panelWidth: CGFloat = 300
    /// Height of the page below the header, the same for every tab (fits the dashboard with a full profile list)
    static let contentHeight: CGFloat = 584
    static let labelFont = Font.system(size: 11)
    static let valueFont = Font.system(size: 11, weight: .medium).monospacedDigit()
    static let hairline = Color.primary.opacity(0.12)

    static func batteryColor(_ percent: Int) -> Color {
        percent > 50 ? .green : percent > 20 ? .yellow : .red
    }
}

/// ───── TITLE ─────
struct SectionHeader: View {
    let title: LocalizedStringKey
    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        HStack(spacing: 6) {
            line
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
                .fixedSize()
            line
        }
        .padding(.top, 6)
        .padding(.bottom, 2)
    }

    private var line: some View { Rectangle().fill(Theme.hairline).frame(height: 1) }
}

/// Label ··· value
struct InfoRow<Value: View>: View {
    let label: LocalizedStringKey
    let help: LocalizedStringKey?
    let value: () -> Value

    init(_ label: LocalizedStringKey, help: LocalizedStringKey? = nil, @ViewBuilder value: @escaping () -> Value) {
        self.label = label
        self.help = help
        self.value = value
    }

    var body: some View {
        HStack(spacing: 4) {
            Text(label).font(Theme.labelFont)
            if let help {
                Image(systemName: "info.circle")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
                    .help(Text(help))
            }
            Spacer(minLength: 8)
            value()
                .font(Theme.valueFont)
                .foregroundStyle(.secondary)
        }
        .frame(minHeight: 20)
    }
}

/// Horizontal battery gauge + percentage
struct BatteryBar: View {
    let percent: Int?
    var charging = false

    var body: some View {
        HStack(spacing: 6) {
            if charging {
                Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundStyle(.yellow)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.1))
                    Capsule()
                        .fill(Theme.batteryColor(percent ?? 0).gradient)
                        .frame(width: geo.size.width * CGFloat(percent ?? 0) / 100)
                }
            }
            .frame(width: 80, height: 5)
            Text(percent.map { "\($0)%" } ?? "–")
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .frame(width: 36, alignment: .trailing)
        }
    }
}

/// Stepped line chart with a soft gradient underneath (values 0…100)
struct HistoryChart: View {
    let values: [Double]
    var color: Color = .green

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Path { p in
                    for f in [0.0, 0.5, 1.0] {
                        p.move(to: CGPoint(x: 0, y: h * f))
                        p.addLine(to: CGPoint(x: w, y: h * f))
                    }
                }
                .stroke(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [2, 3]))

                if values.count > 1 {
                    let pts = values.enumerated().map {
                        CGPoint(x: w * CGFloat($0.offset) / CGFloat(values.count - 1),
                                y: h * (1 - CGFloat(min(max($0.element, 0), 100)) / 100))
                    }
                    let line = steps(pts)
                    var area = line
                    let _ = area.addLine(to: CGPoint(x: w, y: h))
                    let _ = area.addLine(to: CGPoint(x: 0, y: h))
                    area.fill(LinearGradient(colors: [color.opacity(0.35), color.opacity(0.03)],
                                             startPoint: .top, endPoint: .bottom))
                    line.stroke(color, lineWidth: 1.2)
                } else {
                    Text("No data yet").font(.system(size: 10)).foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func steps(_ pts: [CGPoint]) -> Path {
        Path { p in
            p.move(to: pts[0])
            for i in 1..<pts.count {
                p.addLine(to: CGPoint(x: pts[i].x, y: pts[i - 1].y))
                p.addLine(to: pts[i])
            }
        }
    }
}

/// Compact segmented control drawn by hand (consistent look, small size)
struct PillPicker<T: Hashable>: View {
    struct Option: Identifiable {
        let value: T
        let title: LocalizedStringKey
        var icon: String? = nil
        var id: T { value }
    }

    let options: [Option]
    let selection: T?
    let onSelect: (T) -> Void
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let on = option.value == selection
                Button {
                    if !on { onSelect(option.value) }
                } label: {
                    HStack(spacing: 4) {
                        if let icon = option.icon { Image(systemName: icon) }
                        Text(option.title)
                    }
                    .font(.system(size: 11, weight: on ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 22)
                    .background {
                        // one highlight that slides between segments
                        if on {
                            RoundedRectangle(cornerRadius: 5).fill(Color.accentColor)
                                .matchedGeometryEffect(id: "highlight", in: highlight)
                        }
                    }
                    .foregroundStyle(on ? Color.white : Color.primary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.snappy(duration: 0.25), value: selection)
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.07)))
    }
}

/// Full-width soft button for footer actions: readable text on a subtle fill,
/// in the same family as the pill pickers (plain blue links get lost on the dark panel)
struct ChipButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ChipBody(configuration: configuration)
    }

    private struct ChipBody: View {
        let configuration: Configuration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 26)
                .background(RoundedRectangle(cornerRadius: 7)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.16 : hovering ? 0.11 : 0.07)))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

/// Small borderless icon button used in headers and toolbars
struct IconButton: View {
    let systemName: String
    let help: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(Text(help))
    }
}
