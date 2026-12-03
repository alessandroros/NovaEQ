import AppKit
import SwiftUI

/// ChatMix section of the Settings page: on/off and the list of apps treated as chat.
struct ChatMixSettings: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        SectionHeader("ChatMix")
        if AppState.chatMixSupported {
            InfoRow("ChatMix", help: "Press the volume dial on the base or the headset to switch it between volume and ChatMix, then turn it to balance game and chat apps") {
                Toggle("", isOn: Binding(get: { state.chatMixEnabled }, set: { state.setChatMixEnabled($0) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.mini)
            }
            if let error = state.chatMixError {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if state.chatMixEnabled {
                InfoRow("Chat apps", help: "Every other app counts as game audio") {
                    addMenu
                }
                ForEach(installedChatApps, id: \.bundleID) { app in
                    ChatAppRow(app: app) { state.removeChatApp(app.bundleID) }
                }
            }
        } else {
            Text("ChatMix needs macOS 14.2 or later.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    /// Chat apps from the list that are installed on this Mac (the defaults include apps you may not have)
    private var installedChatApps: [AppInfo] {
        state.chatApps.compactMap(AppInfo.init(bundleID:))
    }

    private var addMenu: some View {
        Menu {
            let candidates = NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular }
                .compactMap { $0.bundleIdentifier }
                .filter { !state.chatApps.contains($0) && $0 != Bundle.main.bundleIdentifier }
                .compactMap(AppInfo.init(bundleID:))
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            if candidates.isEmpty {
                Text("Open the app first, then add it here")
            }
            ForEach(candidates, id: \.bundleID) { app in
                Button { state.addChatApp(app.bundleID) } label: { Text(verbatim: app.name) }
            }
        } label: {
            Label("Add", systemImage: "plus")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

struct AppInfo {
    let bundleID: String
    let name: String
    let icon: NSImage

    init?(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        self.bundleID = bundleID
        name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        icon = NSWorkspace.shared.icon(forFile: url.path)
    }
}

private struct ChatAppRow: View {
    let app: AppInfo
    let onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 7) {
            Image(nsImage: app.icon).resizable().frame(width: 16, height: 16)
            Text(verbatim: app.name).font(.system(size: 11)).lineLimit(1)
            Spacer()
            Button(action: onRemove) { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .opacity(hovering ? 1 : 0.4)
                .help(Text("Remove"))
        }
        .padding(.horizontal, 6)
        .frame(height: 22)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(hovering ? 0.06 : 0)))
        .onHover { hovering = $0 }
    }
}
