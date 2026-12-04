import NovaCore
import SwiftUI

struct PanelView: View {
    @EnvironmentObject var state: AppState
    @State private var showingSettings: Bool
    @ObservedObject private var updates = UpdateChecker.shared

    init(showingSettings: Bool = false) {
        _showingSettings = State(initialValue: showingSettings)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            // Both tabs get the same fixed height, so the menu bar window never
            // resizes or jumps when switching; the pages slide sideways instead.
            ZStack(alignment: .top) {
                if showingSettings {
                    SettingsView()
                        .padding(.horizontal, 12)
                        .transition(.push(from: .trailing))
                } else {
                    DashboardView()
                        .padding(.horizontal, 12)
                        .transition(.push(from: .leading))
                }
            }
            .frame(height: Theme.contentHeight, alignment: .top)
            .clipped()
        }
        .frame(width: Theme.panelWidth)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(state.connected ? Color.green : Color.secondary.opacity(0.4))
                .frame(width: 6, height: 6)
            Text(verbatim: "NovaEQ").font(.system(size: 13, weight: .semibold))
                .fixedSize()
                .padding(.trailing, updates.available == nil ? 6 : 0)
            if let release = updates.available {
                // a newer release exists: the details and the button are in Settings → App
                Button {
                    withAnimation(.snappy(duration: 0.28)) { showingSettings = true }
                } label: {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .help(Text("NovaEQ \(release.version) is available"))
                .padding(.trailing, 2)
            }
            PillPicker(options: [
                .init(value: false, title: "Overview", icon: "headphones"),
                .init(value: true, title: "Settings", icon: "slider.horizontal.3"),
            ], selection: showingSettings) { tab in
                withAnimation(.snappy(duration: 0.28)) { showingSettings = tab }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        // the base answers in a few ms: read everything fresh whenever the panel opens
        // (the menu bar panel is the app's only window, so "became key" means "was opened")
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            state.refreshSettings()
        }
    }
}

// MARK: - Dashboard

struct DashboardView: View {
    @EnvironmentObject var state: AppState
    @State private var newName = ""
    @State private var showingSave = false
    @State private var renaming: EQProfile?
    @State private var renameText = ""

    private var s: NovaSettings { state.settings }
    private var headsetOn: Bool { state.connected && s.headsetConnected == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeader("Headset")
            if state.hasWireless {
                InfoRow("Battery") {
                    BatteryBar(percent: headsetOn ? s.headsetBattery : nil, charging: s.headsetStatus == .charging)
                }
                InfoRow("Spare battery") { BatteryBar(percent: state.connected ? s.spareBattery : nil) }
            }
            InfoRow("Status") { Text(statusText).lineLimit(1) }
            if state.model?.isExperimental == true { ExperimentalNote() }
            if !state.connected, let other = state.unsupportedHeadset {
                UnsupportedHeadsetNote(headset: other)
            }
            if state.chatMixEnabled {
                InfoRow("ChatMix") {
                    HStack(spacing: 8) {
                        Label("\(state.chatMixLevels.game)%", systemImage: "gamecontroller")
                        Label("\(state.chatMixLevels.chat)%", systemImage: "bubble.left.and.bubble.right")
                    }
                    .labelStyle(.titleAndIcon)
                }
            }
            if state.hasWireless {
                HistoryChart(values: state.batteryHistory.map { Double($0.percent) })
                    .frame(height: 38)
                    .padding(.top, 2)

                SectionHeader("Noise control")
                PillPicker(options: [
                    .init(value: NovaSettings.NoiseMode.off, title: "Off", icon: "speaker.wave.2"),
                    .init(value: .transparency, title: "Transparency", icon: "ear"),
                    .init(value: .anc, title: "ANC", icon: "waveform.slash"),
                ], selection: s.noiseMode, onSelect: state.setNoiseMode)
                .disabled(!state.connected)
                .opacity(state.connected ? 1 : 0.5)
                if state.connected && !headsetOn {
                    Text("Headset off: your choice is applied when you turn it on")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            SectionHeader("Equalizer")
            eqToolbar
            EqualizerView(bands: $state.bands)
                .frame(height: 150)
                .opacity(state.connected ? 1 : 0.5)

            SectionHeader("Profiles")
            profileList
        }
    }

    private var statusText: String {
        guard state.connected else {
            if state.unsupportedHeadset != nil { return String(localized: "Not supported yet") }
            return String(localized: "Base station not connected")
        }
        guard s.headsetConnected == true else {
            return s.headsetConnected == nil ? String(localized: "Connected") : String(localized: "Base connected · headset off")
        }
        switch s.headsetStatus {
        case .charging?: return String(localized: "Charging")
        case .charged?: return String(localized: "Charged")
        default: return String(localized: "Connected")
        }
    }

    // MARK: Equalizer toolbar

    private var eqToolbar: some View {
        HStack(spacing: 2) {
            Group {
                if let preset = state.basePreset {
                    Text("Base preset: \(basePresetName(preset))")
                } else if let sel = state.selected {
                    Text(state.isModified ? String(localized: "\(sel.displayName) (modified)") : sel.displayName)
                } else {
                    Text("Unsaved")
                }
            }
            .font(.system(size: 11, weight: .medium))
            .lineLimit(1)
            Spacer()
            Menu {
                ForEach(NovaSettings.basePresetNames.indices, id: \.self) { i in
                    Button(basePresetName(i)) { state.selectBasePreset(i) }
                }
                Menu("Game presets") {
                    ForEach(NovaSettings.gamePresetNames.keys.sorted(), id: \.self) { i in
                        Button(basePresetName(i)) { state.selectBasePreset(i) }
                    }
                }
            } label: {
                Image(systemName: "dial.medium").font(.system(size: 12, weight: .medium))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .foregroundStyle(.secondary)
            .help(Text("Base presets"))
            .frame(width: 22, height: 22)
            IconButton(systemName: "arrow.counterclockwise", help: "Reset", action: state.resetBands)
            if let sel = state.selected, !sel.builtIn, state.isModified, state.basePreset == nil {
                IconButton(systemName: "square.and.arrow.down", help: "Update", action: state.overwriteSelected)
            }
            IconButton(systemName: "plus", help: "Save as…") { newName = ""; showingSave = true }
                .popover(isPresented: $showingSave, arrowEdge: .bottom) { savePopover }
        }
    }

    private var savePopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Profile name").font(.headline)
            TextField("e.g. Movie night", text: $newName)
                .textFieldStyle(.roundedBorder)
                .frame(width: 200)
                .onSubmit(save)
            HStack {
                Spacer()
                Button("Cancel") { showingSave = false }
                Button("Save", action: save).keyboardShortcut(.defaultAction)
            }
        }
        .padding(12)
    }

    private func save() {
        state.saveAsNew(name: newName)
        showingSave = false
    }

    private func basePresetName(_ index: Int) -> String {
        if NovaSettings.basePresetNames.indices.contains(index) {
            return String(localized: String.LocalizationValue(NovaSettings.basePresetNames[index]))
        }
        return NovaSettings.gamePresetNames[index] ?? "#\(index)"
    }

    // MARK: Profiles

    private var profileList: some View {
        ScrollView {
            VStack(spacing: 1) {
                ForEach(state.allProfiles) { profile in
                    ProfileRow(profile: profile,
                               isSelected: state.basePreset == nil && profile.id == state.selectedID,
                               onSelect: { state.select(profile) },
                               onRename: { renaming = profile; renameText = profile.name },
                               onDelete: { state.delete(profile) })
                }
            }
        }
        // the wired base has no battery or noise sections: the list gets their room
        .frame(height: min(CGFloat(state.allProfiles.count) * 25, state.hasWireless ? 150 : 330))
        .alert("Rename profile", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) { renaming = nil }
            Button("Rename") {
                if let p = renaming { state.rename(p, to: renameText) }
                renaming = nil
            }
        }
    }
}

struct ProfileRow: View {
    let profile: EQProfile
    let isSelected: Bool
    let onSelect: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.18))
                .frame(width: 6, height: 6)
            Text(profile.displayName)
                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
            if profile.builtIn {
                Text("preset").font(.system(size: 9)).foregroundStyle(.tertiary)
            }
            Spacer()
            if !profile.builtIn && hovering {
                Button(action: onRename) { Image(systemName: "pencil") }.buttonStyle(.borderless)
                Button(action: onDelete) { Image(systemName: "trash") }.buttonStyle(.borderless)
            }
            MiniCurve(bands: profile.bands)
                .frame(width: 46, height: 12)
        }
        .font(.system(size: 10))
        .padding(.horizontal, 6)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 5)
            .fill(isSelected ? Color.accentColor.opacity(0.14) : hovering ? Color.primary.opacity(0.06) : .clear))
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onHover { hovering = $0 }
        .contextMenu {
            if !profile.builtIn {
                Button("Rename…", action: onRename)
                Button("Delete", role: .destructive, action: onDelete)
            }
        }
    }
}

extension EQProfile {
    /// Built-in presets are translated; user profiles keep the name the user typed.
    var displayName: String {
        builtIn ? String(localized: String.LocalizationValue(name)) : name
    }
}

/// The wired Nova Pro is supported from Linux-Arctis-Manager's documentation, not tested here yet
private struct ExperimentalNote: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "flask").foregroundStyle(.orange)
            Text("Experimental support for this model.")
                .font(.system(size: 11))
            Link("Report a problem", destination: URL(string: "https://github.com/alessandroros/NovaEQ/issues/new?title=Arctis%20Nova%20Pro%20(wired)%3A%20")!)
                .font(.system(size: 11))
        }
        .padding(.vertical, 2)
    }
}

/// An Arctis Nova other than the Nova Pro Wireless is plugged in: say so and let the
/// owner ask for support (the issue is prefilled with the model name and USB id)
private struct UnsupportedHeadsetNote: View {
    let headset: OtherHeadsetWatcher.Headset

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "info.circle.fill").foregroundStyle(Color.accentColor)
                Text("NovaEQ found your \(headset.name), but it only supports the Arctis Nova Pro Wireless for now.")
                    .font(.system(size: 11))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Link(destination: issueURL) {
                Label("Ask for support on GitHub", systemImage: "arrow.up.right.square")
            }
            .buttonStyle(ChipButtonStyle())
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.12)))
        .padding(.vertical, 2)
    }

    private var issueURL: URL {
        var c = URLComponents(string: "https://github.com/alessandroros/NovaEQ/issues/new")!
        c.queryItems = [
            .init(name: "title", value: "Support for \(headset.name) (\(headset.usbID))"),
            .init(name: "body", value: """
                Model: \(headset.name)
                USB id: \(headset.usbID)

                I can test a development build with this headset: yes / no
                """),
        ]
        return c.url!
    }
}
