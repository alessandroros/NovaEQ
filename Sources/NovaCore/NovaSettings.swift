import Foundation

/// Base/headset state rebuilt from HID reports (reads and unsolicited notifications).
public struct NovaSettings: Equatable, CustomStringConvertible {
    public enum NoiseMode: Int { case off = 0, transparency = 1, anc = 2 }
    public enum BatteryStatus: Int { case disconnected = 1, charging = 2, charged = 4, discharging = 8 }
    public enum BluetoothState: Equatable { case off, pairing, connected, notConnected, busy, error }

    /// Base station EQ presets that are not game-specific (index = firmware value; 4 = custom)
    public static let basePresetNames = ["Flat", "Bass Boost", "Focus", "Smiley"]
    public static let customPreset = 4

    // Audio / microphone
    public var sidetone: Int?            // 0-3
    public var micVolume: Int?           // 1-10 (0 = muted)
    public var highGain: Bool?
    public var eqPreset: Int?            // 0-3 base presets, 4 custom, 5-18 game presets
    public var volumePercent: Int?       // volume set on the base knob
    public var surround: Bool?
    // Base / display
    public var oledBrightness: Int?      // 1-10
    public var dimTimerMinutes: Int?     // 0 = never
    public var simpleHomeScreen: Bool?
    // Headset
    public var micLEDBrightness: Int?    // 1-10
    public var autoOffMinutes: Int?      // 0 = never
    public var rangeMode: Bool?          // false = Speed, true = Range
    // Bluetooth
    public var bluetoothOnStartup: Bool?
    public var bluetoothCall: Int?       // 0 off, 1 on, 2 auto
    public var bluetooth: BluetoothState?
    // Read-only
    public var noiseMode: NoiseMode?
    public var transparencyLevel: Int?   // 1-10
    public var micMuted: Bool?
    public var headsetBattery: Int?      // %
    public var spareBattery: Int?        // % of the spare battery in the base
    public var headsetStatus: BatteryStatus?
    public var headsetConnected: Bool?

    public init() {}

    /// Timer values accepted by the base (index = firmware value)
    public static let timerMinutes = [0, 1, 5, 10, 15, 30, 60]

    public static func timerEnum(forMinutes m: Int) -> UInt8 {
        UInt8(timerMinutes.firstIndex(of: m) ?? 0)
    }

    private static func minutes(_ e: UInt8) -> Int? {
        Int(e) < timerMinutes.count ? timerMinutes[Int(e)] : nil
    }

    private static func percent(_ level: UInt8) -> Int { Int((Double(min(level, 8)) / 8 * 100).rounded()) }

    public mutating func apply(report r: [UInt8]) {
        guard r.count >= 3, r[0] == 0x06 else { return }
        func b(_ i: Int) -> UInt8? { i < r.count ? r[i] : nil }

        switch r[1] {
        case 0x20 where r.count >= 19: // audio settings
            volumePercent = Int((Double(min(r[3], 56)) / 56 * 100).rounded())
            highGain = r[4] == 2
            surround = r[5] == 1
            eqPreset = Int(r[6])
            micVolume = Int(r[17])
            sidetone = Int(r[18])
        case 0x80 where r.count >= 6: // display
            dimTimerMinutes = Self.minutes(r[2])
            oledBrightness = Int(r[3])
            simpleHomeScreen = r[5] == 1
        case 0xB0 where r.count >= 16: // wireless / headset
            bluetoothOnStartup = r[2] == 1
            bluetoothCall = Int(r[3])
            bluetooth = Self.bluetoothState(mode: r[4], status: r[5])
            headsetBattery = Self.percent(r[6])
            spareBattery = Self.percent(r[7])
            transparencyLevel = Int(r[8])
            micMuted = r[9] == 1
            noiseMode = NoiseMode(rawValue: Int(r[10]))
            micLEDBrightness = Int(r[11])
            autoOffMinutes = Self.minutes(r[12])
            rangeMode = r[13] == 1
            headsetConnected = r[14] == 8
            headsetStatus = BatteryStatus(rawValue: Int(r[15]))
        // unsolicited notifications (knob changes or acknowledgements)
        case 0x27: highGain = b(2) == 2
        case 0x2E: eqPreset = b(2).map(Int.init)
        case 0x37: micVolume = b(2).map(Int.init)
        case 0x39: sidetone = b(2).map(Int.init)
        case 0x83: dimTimerMinutes = b(2).flatMap(Self.minutes)
        case 0x85: oledBrightness = b(2).map(Int.init)
        case 0x89: simpleHomeScreen = b(2) == 1
        case 0xB2: bluetoothOnStartup = b(2) == 1
        case 0xB3: bluetoothCall = b(2).map(Int.init)
        case 0xBF: micLEDBrightness = b(2).map(Int.init)
        case 0xC1: autoOffMinutes = b(2).flatMap(Self.minutes)
        case 0xC3: rangeMode = b(2) == 1
        case 0xBD: noiseMode = b(2).flatMap { NoiseMode(rawValue: Int($0)) }
        case 0xB9: transparencyLevel = b(2).map(Int.init)
        case 0xB7 where r.count >= 4:
            headsetBattery = Self.percent(r[2])
            spareBattery = Self.percent(r[3])
        default: break
        }
    }

    private static func bluetoothState(mode: UInt8, status: UInt8) -> BluetoothState {
        switch mode {
        case 1: return .off
        case 2: return .pairing
        default:
            switch status {
            case 1: return .connected
            case 4: return .busy
            case 8: return .error
            default: return .notConnected
            }
        }
    }

    public var description: String {
        func s<T>(_ v: T?) -> String { v.map { "\($0)" } ?? "?" }
        return """
        cuffia: \(s(headsetConnected.map { $0 ? "collegata" : "non collegata" })), batteria \(s(headsetBattery))% (\(s(headsetStatus))), scorta \(s(spareBattery))%
        rumore: \(s(noiseMode)), trasparenza \(s(transparencyLevel))/10, mic muto \(s(micMuted))
        sidetone \(s(sidetone))/3, volume mic \(s(micVolume))/10, guadagno alto \(s(highGain))
        display: luminosità \(s(oledBrightness))/10, oscuramento \(s(dimTimerMinutes)) min, home semplice \(s(simpleHomeScreen))
        LED mic \(s(micLEDBrightness))/10, spegnimento auto \(s(autoOffMinutes)) min, modalità \(s(rangeMode.map { $0 ? "Range" : "Speed" }))
        bluetooth: \(s(bluetooth)), all'avvio \(s(bluetoothOnStartup)), chiamate \(s(bluetoothCall))
        preset EQ \(s(eqPreset)), volume \(s(volumePercent))%, surround \(s(surround))
        """
    }
}
