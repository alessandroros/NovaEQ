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
    @Published private(set) var settings = NovaSettings()
    /// A preset stored in the base (0-3, or a game preset chosen on the knob) instead of our custom EQ
    @Published private(set) var basePreset: Int? = UserDefaults.standard.object(forKey: "basePreset") as? Int {
        didSet { if !demo { UserDefaults.standard.set(basePreset, forKey: "basePreset") } }
    }
    /// Headset battery over the last 12 hours (in memory only)
    @Published private(set) var batteryHistory: [BatteryPoint] = []
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled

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
        set(.noiseMode, mode.rawValue, persist: false) { $0.noiseMode = mode }
    }

    func refreshSettings() { device.requestAllSettings() }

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
    }

    private func handle(_ report: [UInt8]) {
        guard report.count > 1 else { return }
        settings.apply(report: report)
        if report[1] == NovaDevice.Command.readWireless.rawValue || report[1] == NovaDevice.Command.battery.rawValue {
            recordBattery()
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
