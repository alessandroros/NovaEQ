import NovaCore
import SwiftUI

/// Settings page: base station controls (everything except the gaming features) and app options.
struct SettingsView: View {
    @EnvironmentObject var state: AppState
    private var s: NovaSettings { state.settings }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Group {
                    SectionHeader("Microphone")
                    InfoRow("Sidetone", help: "How much of your own voice you hear in the headset") {}
                    PillPicker(options: [
                        .init(value: 0, title: "Off"), .init(value: 1, title: "Low"),
                        .init(value: 2, title: "Medium"), .init(value: 3, title: "High"),
                    ], selection: s.sidetone) { v in state.set(.sidetone, v) { $0.sidetone = v } }
                    levelRow("Mic volume", value: s.micVolume) { v in state.set(.micVolume, v) { $0.micVolume = v } }
                    levelRow("Mic mute LED", value: s.micLEDBrightness) { v in
                        state.set(.micLEDBrightness, v) { $0.micLEDBrightness = v }
                    }

                    SectionHeader("Audio")
                    levelRow("Transparency level", value: s.transparencyLevel) { v in
                        state.set(.transparencyLevel, v) { $0.transparencyLevel = v }
                    }
                    toggleRow("High gain", help: "More maximum volume; may add hiss and distortion", isOn: s.highGain) { on in
                        state.set(.highGain, on ? 2 : 1) { $0.highGain = on }
                    }
                    InfoRow("Base volume") { Text(s.volumePercent.map { "\($0)%" } ?? "–") }
                    InfoRow("Surround") { Text(s.surround == true ? "On" : "Off") }
                }
                .disabled(!state.connected)

                ChatMixSettings()

                Group {
                    SectionHeader("Wireless")
                    InfoRow("Mode", help: "Speed: lowest latency (gaming). Range: more stable connection over a longer distance, ideal for music") {}
                    PillPicker(options: [.init(value: false, title: "Speed"), .init(value: true, title: "Range")],
                               selection: s.rangeMode) { range in
                        state.set(.wirelessMode, range ? 1 : 0) { $0.rangeMode = range }
                    }
                    timerRow("Auto power off", value: s.autoOffMinutes) { m in
                        state.set(.autoOff, Int(NovaSettings.timerEnum(forMinutes: m))) { $0.autoOffMinutes = m }
                    }
                    InfoRow("Bluetooth") { Text(bluetoothLabel) }
                    toggleRow("Bluetooth at power on", help: "Turns on the headset Bluetooth when you power it on",
                              isOn: s.bluetoothOnStartup) { on in
                        state.set(.bluetoothOnStartup, on ? 1 : 0) { $0.bluetoothOnStartup = on }
                    }
                    InfoRow("Bluetooth calls", help: "How the headset handles audio during Bluetooth calls") {}
                    PillPicker(options: [.init(value: 0, title: "Off"), .init(value: 1, title: "On"), .init(value: 2, title: "Auto")],
                               selection: s.bluetoothCall) { v in state.set(.bluetoothCall, v) { $0.bluetoothCall = v } }

                    SectionHeader("Base station display")
                    levelRow("Brightness", value: s.oledBrightness) { v in
                        state.set(.oledBrightness, v) { $0.oledBrightness = v }
                    }
                    timerRow("Dim after", value: s.dimTimerMinutes) { m in
                        state.set(.dimTimer, Int(NovaSettings.timerEnum(forMinutes: m))) { $0.dimTimerMinutes = m }
                    }
                    InfoRow("Home screen") {}
                    PillPicker(options: [.init(value: false, title: "Detailed"), .init(value: true, title: "Simple")],
                               selection: s.simpleHomeScreen) { simple in
                        state.set(.homeScreen, simple ? 1 : 0) { $0.simpleHomeScreen = simple }
                    }
                }
                .disabled(!state.connected)

                SectionHeader("App")
                toggleRow("Open at login", isOn: state.launchAtLogin) { state.setLaunchAtLogin($0) }
                InfoRow("Language") { LanguageMenu() }
                InfoRow("Version") { Text(verbatim: appVersion) }
                HStack(spacing: 8) {
                    Link(destination: URL(string: "https://github.com/alessandroros/NovaEQ")!) {
                        Label("GitHub", systemImage: "arrow.up.right.square")
                    }
                    Button { NSApp.terminate(nil) } label: {
                        Label("Quit NovaEQ", systemImage: "power")
                    }
                }
                .buttonStyle(ChipButtonStyle())
                .padding(.top, 8)
            }
            .padding(.vertical, 2)
            .padding(.bottom, 8)
        }
        .scrollIndicators(.never)
        // `--scroll-end` opens the page scrolled to the bottom (design snapshots)
        .defaultScrollAnchor(CommandLine.arguments.contains("--scroll-end") ? .bottom : .top)
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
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

    // MARK: - Rows

    private func levelRow(_ title: LocalizedStringKey, value: Int?, set: @escaping (Int) -> Void) -> some View {
        InfoRow(title) {
            HStack(spacing: 6) {
                Slider(value: Binding(get: { Double(value ?? 1) },
                                      set: { let v = Int($0.rounded()); if v != value { set(v) } }),
                       in: 1...10, step: 1)
                    .controlSize(.mini)
                    .frame(width: 110)
                Text(value.map(String.init) ?? "–").frame(width: 18, alignment: .trailing)
            }
        }
    }

    private func toggleRow(_ title: LocalizedStringKey, help: LocalizedStringKey? = nil, isOn: Bool?,
                           set: @escaping (Bool) -> Void) -> some View {
        InfoRow(title, help: help) {
            Toggle("", isOn: Binding(get: { isOn ?? false }, set: { if $0 != isOn { set($0) } }))
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.mini)
        }
    }

    private func timerRow(_ title: LocalizedStringKey, value: Int?, set: @escaping (Int) -> Void) -> some View {
        InfoRow(title) {
            Menu {
                ForEach(NovaSettings.timerMinutes, id: \.self) { m in
                    Button { if m != value { set(m) } } label: { timerLabel(m) }
                }
            } label: {
                HStack(spacing: 3) {
                    value.map { timerLabel($0) } ?? Text(verbatim: "–")
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 8))
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }

    private func timerLabel(_ minutes: Int) -> Text {
        minutes == 0 ? Text("Never") : Text("\(minutes) min")
    }
}
