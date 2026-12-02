import NovaCore
import SwiftUI

struct PanelView: View {
    @EnvironmentObject var state: AppState
    @State private var newName = ""
    @State private var showingSave = false
    @State private var renaming: EQProfile?
    @State private var renameText = ""
    @AppStorage("tab") private var tab = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            noiseControl
            Picker("", selection: $tab) {
                Text("Equalizer").tag(0)
                Text("Settings").tag(1)
            }
            .pickerStyle(.segmented).labelsHidden()
            if tab == 0 {
                EqualizerView(bands: $state.bands)
                    .frame(height: 190)
                    .opacity(state.connected ? 1 : 0.5)
                actions
                Divider()
                profileList
            } else {
                SettingsView()
            }
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 400)
    }

    // MARK: - Sections

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Arctis Nova Pro").font(.headline)
                Text(statusText).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Circle()
                .fill(state.connected ? Color.green : Color.secondary.opacity(0.4))
                .frame(width: 8, height: 8)
        }
    }

    /// Off / Transparency / ANC, always one click away
    private var noiseControl: some View {
        let modes: [(NovaSettings.NoiseMode, LocalizedStringKey, String)] = [
            (.off, "Off", "speaker.wave.2"),
            (.transparency, "Transparency", "ear"),
            (.anc, "ANC", "waveform.slash"),
        ]
        return HStack(spacing: 6) {
            ForEach(modes, id: \.0) { mode, title, icon in
                let active = state.settings.noiseMode == mode
                Button { state.setNoiseMode(mode) } label: {
                    Label(title, systemImage: icon)
                        .font(.callout.weight(active ? .semibold : .regular))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8)
                            .fill(active ? Color.accentColor : Color.primary.opacity(0.06)))
                        .foregroundStyle(active ? Color.white : Color.primary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .disabled(!state.connected || state.settings.headsetConnected != true)
        .opacity(state.connected && state.settings.headsetConnected == true ? 1 : 0.5)
    }

    private var statusText: String {
        let s = state.settings
        guard state.connected else { return String(localized: "Base station not connected") }
        guard s.headsetConnected == true else {
            return s.headsetConnected == nil ? String(localized: "Connected") : String(localized: "Base connected · headset off")
        }
        let battery = s.headsetBattery.map { "\($0)%" } ?? "–"
        var text = String(localized: "Battery \(battery)")
        if s.headsetStatus == .charging { text += " · " + String(localized: "charging") }
        if let spare = s.spareBattery { text += " · " + String(localized: "spare \("\(spare)%")") }
        return text
    }

    private var actions: some View {
        HStack {
            Group {
                if let preset = state.basePreset {
                    Text("Base preset: \(basePresetName(preset))")
                } else if let sel = state.selected {
                    Text(state.isModified ? String(localized: "\(sel.displayName) (modified)") : sel.displayName)
                } else {
                    Text("Unsaved")
                }
            }
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            Spacer()
            Menu {
                ForEach(NovaSettings.basePresetNames.indices, id: \.self) { i in
                    Button(basePresetName(i)) { state.selectBasePreset(i) }
                }
            } label: {
                Image(systemName: "dial.medium")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(Text("Base presets"))
            Button("Reset", action: state.resetBands)
            if let sel = state.selected, !sel.builtIn, state.isModified {
                Button("Update", action: state.overwriteSelected)
            }
            Button("Save as…") { newName = ""; showingSave = true }
                .buttonStyle(.borderedProminent)
                .popover(isPresented: $showingSave, arrowEdge: .bottom) {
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
        }
        .controlSize(.small)
    }

    private func basePresetName(_ index: Int) -> String {
        NovaSettings.basePresetNames.indices.contains(index)
            ? String(localized: String.LocalizationValue(NovaSettings.basePresetNames[index]))
            : "#\(index)"
    }

    private func save() {
        state.saveAsNew(name: newName)
        showingSave = false
    }

    private var profileList: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("PROFILES").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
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
            .frame(height: min(CGFloat(state.allProfiles.count) * 29, 232))
        }
        .alert("Rename profile", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) { renaming = nil }
            Button("Rename") {
                if let p = renaming { state.rename(p, to: renameText) }
                renaming = nil
            }
        }
    }

    private var footer: some View {
        HStack {
            Toggle("Open at login", isOn: Binding(get: { state.launchAtLogin },
                                                  set: { state.setLaunchAtLogin($0) }))
                .toggleStyle(.checkbox)
            Spacer()
            LanguageMenu()
            Button("Quit") { NSApp.terminate(nil) }
        }
        .controlSize(.small)
        .font(.caption)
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
        HStack(spacing: 8) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
            Text(profile.displayName)
            if profile.builtIn {
                Text("preset").font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            MiniCurve(bands: profile.bands)
                .frame(width: 60, height: 16)
            if !profile.builtIn && hovering {
                Button(action: onRename) { Image(systemName: "pencil") }.buttonStyle(.borderless)
                Button(action: onDelete) { Image(systemName: "trash") }.buttonStyle(.borderless)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6)
            .fill(isSelected ? Color.accentColor.opacity(0.15) : hovering ? Color.primary.opacity(0.06) : .clear))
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
