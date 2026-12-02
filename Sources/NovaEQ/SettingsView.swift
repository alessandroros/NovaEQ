import NovaCore
import SwiftUI

/// "Settings" tab: base station controls (everything except the gaming features).
struct SettingsView: View {
    @EnvironmentObject var state: AppState
    private var s: NovaSettings { state.settings }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                statusCard

                section("Transparency") {
                    levelRow("Transparency level", value: s.transparencyLevel, range: 1...10) { v in
                        state.set(.transparencyLevel, v) { $0.transparencyLevel = v }
                    }
                }

                section("Microphone") {
                    row("Sidetone", help: "How much of your own voice you hear in the headset") {
                        Picker("", selection: binding(s.sidetone ?? 0) { v in
                            state.set(.sidetone, v) { $0.sidetone = v }
                        }) {
                            Text("Off").tag(0); Text("Low").tag(1); Text("Medium").tag(2); Text("High").tag(3)
                        }
                        .pickerStyle(.segmented).labelsHidden()
                    }
                    levelRow("Mic volume", value: s.micVolume, range: 1...10) { v in
                        state.set(.micVolume, v) { $0.micVolume = v }
                    }
                    levelRow("Mic mute LED", value: s.micLEDBrightness, range: 1...10) { v in
                        state.set(.micLEDBrightness, v) { $0.micLEDBrightness = v }
                    }
                }

                section("Audio") {
                    row("Base volume") {
                        Text(s.volumePercent.map { "\($0)%" } ?? "–").monospacedDigit().foregroundStyle(.secondary)
                    }
                    row("Surround") {
                        Text(s.surround == true ? "On" : "Off").foregroundStyle(.secondary)
                    }
                    row("High gain", help: "More maximum volume; may add hiss and distortion") {
                        Toggle("", isOn: binding(s.highGain ?? false) { on in
                            state.set(.highGain, on ? 2 : 1) { $0.highGain = on }
                        })
                        .toggleStyle(.switch).labelsHidden().controlSize(.small)
                    }
                }

                section("Wireless") {
                    row("Mode", help: "Speed: lowest latency (gaming). Range: more stable connection over a longer distance, ideal for music") {
                        Picker("", selection: binding(s.rangeMode ?? false) { range in
                            state.set(.wirelessMode, range ? 1 : 0) { $0.rangeMode = range }
                        }) {
                            Text("Speed").tag(false); Text("Range").tag(true)
                        }
                        .pickerStyle(.segmented).labelsHidden()
                    }
                    timerRow("Auto power off", value: s.autoOffMinutes) { m in
                        state.set(.autoOff, Int(NovaSettings.timerEnum(forMinutes: m))) { $0.autoOffMinutes = m }
                    }
                    row("Bluetooth") {
                        Text(bluetoothLabel).foregroundStyle(.secondary)
                    }
                    row("Bluetooth calls", help: "How the headset handles audio during Bluetooth calls") {
                        Picker("", selection: binding(s.bluetoothCall ?? 0) { v in
                            state.set(.bluetoothCall, v) { $0.bluetoothCall = v }
                        }) {
                            Text("Off").tag(0); Text("On").tag(1); Text("Auto").tag(2)
                        }
                        .pickerStyle(.segmented).labelsHidden()
                    }
                    row("Bluetooth at power on", help: "Turns on the headset Bluetooth when you power it on") {
                        Toggle("", isOn: binding(s.bluetoothOnStartup ?? false) { on in
                            state.set(.bluetoothOnStartup, on ? 1 : 0) { $0.bluetoothOnStartup = on }
                        })
                        .toggleStyle(.switch).labelsHidden().controlSize(.small)
                    }
                }

                section("Base station display") {
                    levelRow("Brightness", value: s.oledBrightness, range: 1...10) { v in
                        state.set(.oledBrightness, v) { $0.oledBrightness = v }
                    }
                    timerRow("Dim after", value: s.dimTimerMinutes) { m in
                        state.set(.dimTimer, Int(NovaSettings.timerEnum(forMinutes: m))) { $0.dimTimerMinutes = m }
                    }
                    row("Home screen") {
                        Picker("", selection: binding(s.simpleHomeScreen ?? false) { simple in
                            state.set(.homeScreen, simple ? 1 : 0) { $0.simpleHomeScreen = simple }
                        }) {
                            Text("Detailed").tag(false); Text("Simple").tag(true)
                        }
                        .pickerStyle(.segmented).labelsHidden()
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .frame(height: 430)
        .disabled(!state.connected)
        .opacity(state.connected ? 1 : 0.5)
    }

    // MARK: - Status (read only)

    private var statusCard: some View {
        HStack(spacing: 0) {
            stat("Headset", value: s.headsetConnected == false ? String(localized: "off") : s.headsetBattery.map { "\($0)%" } ?? "–",
                 icon: s.headsetStatus == .charging ? "battery.100.bolt" : "battery.75")
            stat("Spare", value: s.spareBattery.map { "\($0)%" } ?? "–", icon: "battery.100")
            stat("Noise", value: noiseLabel, icon: s.noiseMode == .anc ? "ear.trianglebadge.exclamationmark" : "ear")
            stat("Mic", value: s.micMuted == true ? String(localized: "muted") : String(localized: "on"), icon: s.micMuted == true ? "mic.slash" : "mic")
        }
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
    }

    private var bluetoothLabel: String {
        switch s.bluetooth {
        case .off?: return String(localized: "Off")
        case .pairing?: return String(localized: "Pairing")
        case .connected?: return String(localized: "Connected")
        case .notConnected?: return String(localized: "Not connected")
        case .busy?: return String(localized: "In use")
        case .error?: return String(localized: "Error")
        case nil: return "–"
        }
    }

    private var noiseLabel: String {
        switch s.noiseMode {
        case .anc?: return "ANC"
        case .transparency?:
            let level = s.transparencyLevel.map { "\($0 * 10)%" } ?? ""
            return String(localized: "Transp. \(level)")
        case .off?: return String(localized: "Off")
        case nil: return "–"
        }
    }

    private func stat(_ title: LocalizedStringKey, value: String, icon: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).foregroundStyle(.secondary)
            Text(value).font(.callout.weight(.semibold)).monospacedDigit().lineLimit(1)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Building blocks

    private func section<C: View>(_ title: LocalizedStringKey, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).textCase(.uppercase).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            content()
        }
    }

    private func row<C: View>(_ title: LocalizedStringKey, help: LocalizedStringKey? = nil, @ViewBuilder _ control: () -> C) -> some View {
        HStack {
            Text(title)
            if let help {
                Image(systemName: "info.circle").foregroundStyle(.tertiary).help(Text(help))
            }
            Spacer(minLength: 12)
            control().frame(maxWidth: 210, alignment: .trailing)
        }
        .font(.callout)
    }

    private func levelRow(_ title: LocalizedStringKey, value: Int?, range: ClosedRange<Int>, set: @escaping (Int) -> Void) -> some View {
        row(title) {
            HStack(spacing: 6) {
                Slider(value: Binding(get: { Double(value ?? range.lowerBound) },
                                      set: { let v = Int($0.rounded()); if v != value { set(v) } }),
                       in: Double(range.lowerBound)...Double(range.upperBound), step: 1)
                    .controlSize(.small)
                Text(value.map(String.init) ?? "–").monospacedDigit().frame(width: 20, alignment: .trailing)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func timerRow(_ title: LocalizedStringKey, value: Int?, set: @escaping (Int) -> Void) -> some View {
        row(title) {
            Picker("", selection: binding(value ?? 0, set)) {
                ForEach(NovaSettings.timerMinutes, id: \.self) { m in
                    Group { if m == 0 { Text("Never") } else { Text("\(m) min") } }.tag(m)
                }
            }
            .labelsHidden().frame(width: 100)
        }
    }

    private func binding<T: Equatable>(_ value: T, _ set: @escaping (T) -> Void) -> Binding<T> {
        Binding(get: { value }, set: { if $0 != value { set($0) } })
    }
}
