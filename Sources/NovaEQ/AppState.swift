import AppKit
import Foundation
import NovaCore
import ServiceManagement

@MainActor
final class AppState: ObservableObject {
    struct BatteryPoint { let date: Date; let percent: Int }

    /// `--demo` fills the UI with sample data and never touches the device (screenshots, design work)
    static let shared = AppState(demo: CommandLine.arguments.contains("--demo"))

    @Published private(set) var userProfiles: [EQProfile] = []
    @Published private(set) var selectedID: UUID?
    @Published var bands: [Double] = Array(repeating: 0, count: NovaDevice.bandCount) {
        didSet { if bands != oldValue { scheduleApply() } }
    }
    @Published private(set) var connected = false
    /// The connected base, nil while none is
    @Published private(set) var model: NovaDevice.Model?
    /// Wireless-only controls (battery, ANC, Bluetooth…) apply; true while nothing is connected
    var hasWireless: Bool { model?.isWireless ?? true }
    @Published private(set) var settings = NovaSettings()
    /// Noise mode picked while the headset was off: the headset ignores the base's value
    /// when it powers on, so it is sent again as soon as the headset connects
    @Published private(set) var pendingNoiseMode: NovaSettings.NoiseMode?
    private var pendingNoiseTask: Task<Void, Never>?
    /// A plugged-in Arctis Nova that NovaEQ does not support yet (Nova 7, Nova Pro wired…)
    @Published private(set) var unsupportedHeadset: OtherHeadsetWatcher.Headset?
    private let otherHeadsets = OtherHeadsetWatcher()
    /// A preset stored in the base (0-3, or a game preset chosen on the knob) instead of our custom EQ
    @Published private(set) var basePreset: Int? = UserDefaults.standard.object(forKey: "basePreset") as? Int {
        didSet { if !demo { UserDefaults.standard.set(basePreset, forKey: "basePreset") } }
    }
    /// Headset battery over the last 12 hours (in memory only)
    @Published private(set) var batteryHistory: [BatteryPoint] = []
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled

    // ChatMix (software, see ChatMixEngine)
    @Published private(set) var chatMixEnabled = UserDefaults.standard.bool(forKey: "chatMixEnabled")
    /// Dial levels 0…100 reported by the base while the dial is in ChatMix mode
    @Published private(set) var chatMixLevels = (game: 100, chat: 100)
    /// Bundle IDs of the apps treated as chat
    @Published private(set) var chatApps: [String] =
        UserDefaults.standard.stringArray(forKey: "chatApps") ?? AppState.defaultChatApps
    /// Why ChatMix could not start (e.g. audio permission denied), shown in Settings
    @Published private(set) var chatMixError: String?
    static let chatMixSupported: Bool = { if #available(macOS 14.2, *) { return true } else { return false } }()

    static let defaultChatApps = [
        "com.hnc.Discord", "us.zoom.xos", "com.microsoft.teams2", "com.tinyspeck.slackmacgap",
        "com.apple.FaceTime", "net.whatsapp.WhatsApp", "ru.keepcoder.Telegram", "com.skype.skype",
    ]
    private var chatMixEngine: AnyObject?

    private let device = NovaDevice()
    private let store = ProfileStore()
    private var applyTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var pollTimer: Timer?
    private let demo: Bool

    var allProfiles: [EQProfile] { EQProfile.builtIns + userProfiles }
    var selected: EQProfile? { allProfiles.first { $0.id == selectedID } }
    /// The sliders no longer match the selected profile
    var isModified: Bool { selected.map { $0.bands != bands } ?? true }

    init(demo: Bool = false) {
        self.demo = demo
        if demo {
            loadDemo()
            if CommandLine.arguments.contains("--demo-wired") { model = .proWired } // screenshots of the wired base
            if CommandLine.arguments.contains("--demo-unsupported") {
                // screenshots of the "not supported yet" state
                connected = false
                settings = NovaSettings()
                unsupportedHeadset = .init(name: "Arctis Nova 7", productID: 0x2202)
            }
            return
        }
        let snap = store.load()
        userProfiles = snap.profiles
        selectedID = snap.selectedID
        bands = snap.currentBands

        device.onConnectionChange = { [weak self] connected in
            Task { @MainActor in self?.handleConnection(connected) }
        }
        device.onReport = { [weak self] report in
            Task { @MainActor in self?.handle(report) }
        }
        device.start()

        otherHeadsets.onChange = { [weak self] list in
            Task { @MainActor in self?.unsupportedHeadset = list.first }
        }
        otherHeadsets.start()

        // give the dial back its normal volume role and restore app audio when NovaEQ quits
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.shutDownChatMix() }
        }

        // battery, ANC and headset state are not always notified: read them again every 30 s
        pollTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.device.send(.readWireless)
                self?.device.send(.readAudio) // volume follows the base knob
            }
        }
    }

    // MARK: - EQ profiles

    func select(_ profile: EQProfile) {
        basePreset = nil
        selectedID = profile.id
        applyTask?.cancel()
        bands = profile.bands
        applyNow(persist: true)
    }

    func saveAsNew(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let profile = EQProfile(name: trimmed.isEmpty ? String(localized: "Profile \(userProfiles.count + 1)") : trimmed, bands: bands)
        userProfiles.append(profile)
        selectedID = profile.id
        device.saveState()
        persist()
    }

    func overwriteSelected() {
        guard let id = selectedID, let i = userProfiles.firstIndex(where: { $0.id == id }) else { return }
        userProfiles[i].bands = bands
        device.saveState()
        persist()
    }

    func rename(_ profile: EQProfile, to name: String) {
        guard let i = userProfiles.firstIndex(where: { $0.id == profile.id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        userProfiles[i].name = trimmed
        persist()
    }

    func delete(_ profile: EQProfile) {
        userProfiles.removeAll { $0.id == profile.id }
        if selectedID == profile.id { selectedID = nil }
        persist()
    }

    func resetBands() { bands = Array(repeating: 0, count: NovaDevice.bandCount) }

    // MARK: - Base station settings

    /// Writes a setting; the flash save is batched shortly after,
    /// so dragging a slider does not write to memory at every step.
    func set(_ command: NovaDevice.Command, _ value: Int, persist: Bool = true,
             _ local: (inout NovaSettings) -> Void) {
        local(&settings)
        device.set(command, UInt8(clamping: value), persist: false)
        guard persist else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            self?.device.saveState()
        }
    }

    /// Uses one of the presets stored in the base instead of the custom EQ
    func selectBasePreset(_ index: Int) {
        applyTask?.cancel()
        basePreset = index
        set(.eqPreset, index) { $0.eqPreset = index }
    }

    /// ANC / transparency / off is headset state: no need to save it to flash
    func setNoiseMode(_ mode: NovaSettings.NoiseMode) {
        pendingNoiseMode = settings.headsetConnected == false ? mode : nil
        set(.noiseMode, mode.rawValue, persist: false) { $0.noiseMode = mode }
    }

    /// The headset just powered on: apply the noise mode picked while it was off
    private func applyPendingNoiseMode() {
        guard let mode = pendingNoiseMode else { return }
        pendingNoiseTask?.cancel()
        pendingNoiseTask = Task { [weak self] in
            // give the headset a moment to finish connecting before talking to it
            try? await Task.sleep(for: .seconds(1.5))
            guard let self, !Task.isCancelled, self.pendingNoiseMode == mode else { return }
            self.pendingNoiseMode = nil
            self.setNoiseMode(mode)
            self.device.requestAllSettings()
        }
    }

    func refreshSettings() { device.requestAllSettings() }

    // MARK: - ChatMix

    func setChatMixEnabled(_ on: Bool) {
        chatMixEnabled = on
        if !demo { UserDefaults.standard.set(on, forKey: "chatMixEnabled") }
        applyChatMix()
    }

    func addChatApp(_ bundleID: String) {
        guard !chatApps.contains(bundleID) else { return }
        chatApps.append(bundleID)
        chatAppsChanged()
    }

    func removeChatApp(_ bundleID: String) {
        chatApps.removeAll { $0 == bundleID }
        chatAppsChanged()
    }

    private func chatAppsChanged() {
        if !demo { UserDefaults.standard.set(chatApps, forKey: "chatApps") }
        if #available(macOS 14.2, *) { (chatMixEngine as? ChatMixEngine)?.chatBundleIDs = chatApps }
    }

    /// Turns the dial's ChatMix mode and the audio engine on or off to match the setting
    private func applyChatMix() {
        guard !demo else { return }
        guard #available(macOS 14.2, *) else { return }
        let wanted = chatMixEnabled && connected
        if connected {
            device.set(.sonarIcon, wanted ? 1 : 0, persist: false)
            device.set(.chatMixEnable, wanted ? 1 : 0, persist: false)
        }
        let engine = (chatMixEngine as? ChatMixEngine) ?? ChatMixEngine()
        chatMixEngine = engine
        engine.chatBundleIDs = chatApps
        engine.setLevels(game: chatMixLevels.game, chat: chatMixLevels.chat)
        guard wanted else {
            engine.stop()
            chatMixError = nil
            return
        }
        do {
            try engine.start()
            chatMixError = nil
        } catch ChatMixEngine.EngineError.noDevice {
            chatMixError = String(localized: "The headset is not available as an audio device")
        } catch {
            NSLog("NovaEQ: ChatMix failed: \(error)")
            chatMixError = String(localized: "ChatMix could not start. Check System Settings → Privacy & Security → Screen & System Audio Recording.")
        }
    }

    private func shutDownChatMix() {
        guard chatMixEnabled, connected else { return }
        device.set(.chatMixEnable, 0, persist: false)
        device.set(.sonarIcon, 0, persist: false)
        if #available(macOS 14.2, *) { (chatMixEngine as? ChatMixEngine)?.stop() }
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("NovaEQ: could not change open at login: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: - Privato

    private func handleConnection(_ isConnected: Bool) {
        connected = isConnected
        model = isConnected ? device.model : nil
        if isConnected {
            if let basePreset {
                device.set(.eqPreset, UInt8(clamping: basePreset), persist: false)
            } else {
                applyNow(persist: false)
            }
            device.requestAllSettings()
        } else {
            settings = NovaSettings()
        }
        applyChatMix()
    }

    private func handle(_ report: [UInt8]) {
        guard report.count > 1 else { return }
        let headsetWasOn = settings.headsetConnected
        settings.apply(report: report)
        if headsetWasOn == false, settings.headsetConnected == true { applyPendingNoiseMode() }
        // while it is off, keep showing the mode the user picked, not the base's stale value
        if settings.headsetConnected == false, let pendingNoiseMode { settings.noiseMode = pendingNoiseMode }
        if report[1] == NovaDevice.Command.readWireless.rawValue || report[1] == NovaDevice.Command.battery.rawValue {
            recordBattery()
        }
        if report[1] == NovaDevice.Command.chatMix.rawValue, report.count > 3 {
            chatMixLevels = (game: Int(report[2]), chat: Int(report[3]))
            if #available(macOS 14.2, *) {
                (chatMixEngine as? ChatMixEngine)?.setLevels(game: chatMixLevels.game, chat: chatMixLevels.chat)
            }
        }
        // Preset changed on the base knob, by another tool, or our own write echoed back.
        // The base does not always notify it, so the audio status read (polled, and on
        // every panel open) is the reliable source.
        if report[1] == NovaDevice.Command.eqPreset.rawValue, report.count > 2 {
            syncBasePreset(Int(report[2]))
        } else if report[1] == NovaDevice.Command.readAudio.rawValue, let preset = settings.eqPreset {
            syncBasePreset(preset)
        }
        // headset powered on/off or reconnected: read everything again
        if report[1] == NovaDevice.Command.connectionChanged.rawValue { device.requestAllSettings() }
    }

    private func syncBasePreset(_ preset: Int) {
        let value = preset == NovaSettings.customPreset ? nil : preset
        if value != basePreset { basePreset = value } // only stored, never written back to the base
    }

    /// While dragging the sliders, sends the EQ with a short debounce, without writing to flash
    private func scheduleApply() {
        basePreset = nil // moving a slider means "use my custom EQ"
        applyTask?.cancel()
        applyTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            self?.applyNow(persist: false)
        }
        persist()
    }

    private func applyNow(persist save: Bool) {
        device.setEqualizer(bands, persist: save)
        persist()
    }

    private func recordBattery() {
        guard settings.headsetConnected == true, let percent = settings.headsetBattery else { return }
        let now = Date()
        batteryHistory.append(.init(date: now, percent: percent))
        batteryHistory.removeAll { now.timeIntervalSince($0.date) > 12 * 3600 }
    }

    private func loadDemo() {
        connected = true
        var s = NovaSettings()
        s.headsetConnected = true
        s.headsetBattery = 75
        s.spareBattery = 100
        s.headsetStatus = .discharging
        s.noiseMode = .anc
        s.transparencyLevel = 8
        s.micMuted = false
        s.sidetone = 1
        s.micVolume = 8
        s.micLEDBrightness = 3
        s.highGain = false
        s.volumePercent = 45
        s.surround = false
        s.eqPreset = 4
        s.rangeMode = true
        s.autoOffMinutes = 30
        s.bluetooth = .connected
        s.bluetoothOnStartup = true
        s.bluetoothCall = 2
        s.oledBrightness = 4
        s.dimTimerMinutes = 5
        s.simpleHomeScreen = false
        settings = s
        chatMixEnabled = true
        chatMixLevels = (game: 100, chat: 64)
        chatApps = AppState.defaultChatApps // never the user's own list: these end up in public screenshots
        userProfiles = [
            EQProfile(name: "Jazz", bands: [3, 2, 1, 0.5, 0, 0, 1, 2, 2.5, 2]),
            EQProfile(name: "Film", bands: [5, 4, 2, 0, -1, 0, 1.5, 2, 1, 0]),
        ]
        selectedID = EQProfile.builtIns[2].id
        bands = EQProfile.builtIns[2].bands
        let now = Date()
        let levels = [100, 100, 100, 87, 87, 87, 87, 75, 75, 75, 75, 75]
        batteryHistory = levels.enumerated().map {
            .init(date: now.addingTimeInterval(Double($0.offset - levels.count) * 1800), percent: $0.element)
        }
    }

    private func persist() {
        guard !demo else { return }
        store.save(.init(profiles: userProfiles, selectedID: selectedID, currentBands: bands))
    }
}
