import Foundation
import IOKit.hid

/// Talks to the SteelSeries Arctis Nova Pro Wireless base station over HID.
///
/// Protocol (from HeadsetControl and Linux-Arctis-Manager): vendor interface 0xFFC0,
/// report ID 0x06, 31-byte packets. Every command is `06 <cmd> <values…>`;
/// settings are made persistent with `06 09` (save to flash).
/// Reads (`06 20`, `06 80`, `06 B0`) answer with an input report starting with the same command;
/// the base also sends unsolicited reports when something is changed on the knob. Those use
/// report ID 0x07 instead of 0x06 (e.g. `07 45 <game> <chat>` while the dial is in ChatMix mode).
public final class NovaDevice {
    public static let vendorID = 0x1038
    public static let productIDs = Model.wirelessIDs + Model.wiredIDs
    public static let bandCount = 10
    public static let bandRange: ClosedRange<Double> = -10...10
    public static let bandStep = 0.5
    public static let bandFrequencies = ["32", "64", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]

    public enum Command: UInt8 {
        case saveToFlash = 0x09
        case readAudio = 0x20
        case highGain = 0x27
        case eqPreset = 0x2E
        case customEQ = 0x33
        case micVolume = 0x37
        /// Dial reports game/chat levels (0-100 each) while ChatMix mode is on
        case chatMix = 0x45
        /// 1 lets the volume dial switch to ChatMix mode (press the dial); Sonar sends this on Windows
        case chatMixEnable = 0x49
        case sidetone = 0x39
        case readUX = 0x80
        /// Shows the Sonar icon on the base display (sent together with ChatMix, as Sonar does)
        case sonarIcon = 0x8D
        case dimTimer = 0x83
        case oledBrightness = 0x85
        case homeScreen = 0x89
        case readWireless = 0xB0
        case bluetoothOnStartup = 0xB2
        case bluetoothCall = 0xB3
        case connectionChanged = 0xB5
        case battery = 0xB7
        case transparencyLevel = 0xB9
        case noiseMode = 0xBD
        case micLEDBrightness = 0xBF
        case autoOff = 0xC1
        case wirelessMode = 0xC3
    }

    /// The supported base stations. The wired Nova Pro (GameDAC Gen 2) shares the wireless base's
    /// protocol minus everything wireless; its command list comes from Linux-Arctis-Manager and
    /// has not been tested by NovaEQ on real hardware yet.
    public enum Model: Sendable, Equatable {
        case proWireless, proWired

        static let wirelessIDs = [0x12E0, 0x12E5, 0x225D] // Nova Pro Wireless, X, X white
        static let wiredIDs = [0x12CB, 0x12FA, 0x12CD]   // Nova Pro, Nova Pro v2, Nova Pro Xbox

        public init?(productID: Int) {
            if Self.wirelessIDs.contains(productID) { self = .proWireless }
            else if Self.wiredIDs.contains(productID) { self = .proWired }
            else { return nil }
        }

        public var name: String { self == .proWireless ? "Arctis Nova Pro Wireless" : "Arctis Nova Pro" }
        /// Battery, ANC/transparency, Bluetooth, wireless mode, auto power off, mic LED, home screen
        public var isWireless: Bool { self == .proWireless }
        /// Supported from another project's documentation, not tested on real hardware yet
        public var isExperimental: Bool { self == .proWired }

        /// Commands this model is known to accept. Anything else is never sent to it.
        public func supports(_ command: Command) -> Bool {
            switch self {
            case .proWireless: return true
            case .proWired:
                switch command {
                case .saveToFlash, .readAudio, .highGain, .eqPreset, .customEQ, .micVolume, .sidetone,
                     .chatMixEnable, .readUX, .sonarIcon, .dimTimer, .oledBrightness:
                    return true
                default:
                    return false
                }
            }
        }
    }

    /// Which base is connected (nil while none is)
    public private(set) var model: Model?

    public var onConnectionChange: ((Bool) -> Void)?
    /// Every input report received from the base (full bytes, report ID included)
    public var onReport: (([UInt8]) -> Void)?

    public private(set) var isConnected = false

    private let manager: IOHIDManager
    private var device: IOHIDDevice?
    private let reportBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 128)

    private static let reportID: UInt8 = 0x06
    private static let packetSize = 31
    private static let eqBaseline = 0x14

    public init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching = Self.productIDs.map { pid -> [String: Any] in
            [
                kIOHIDVendorIDKey: Self.vendorID,
                kIOHIDProductIDKey: pid,
                kIOHIDPrimaryUsagePageKey: 0xFFC0,
            ]
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matching as CFArray)

        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, dev in
            guard let ctx else { return }
            Unmanaged<NovaDevice>.fromOpaque(ctx).takeUnretainedValue().attach(dev)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, dev in
            guard let ctx else { return }
            Unmanaged<NovaDevice>.fromOpaque(ctx).takeUnretainedValue().detach(dev)
        }, ctx)
    }

    deinit {
        stop()
        reportBuffer.deallocate()
    }

    /// Starts looking for the device on the current run loop (usually the main one).
    public func start() {
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    public func stop() {
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        device = nil
    }

    // MARK: - Comandi

    /// Sets the custom EQ (10 bands in dB). Switches the base to the custom preset.
    @discardableResult
    public func setEqualizer(_ bands: [Double], persist: Bool = false) -> Bool {
        guard bands.count == Self.bandCount else { return false }
        guard send(.eqPreset, [0x04]) else { return false }
        let values = bands.map { db -> UInt8 in
            let clamped = min(max(db, Self.bandRange.lowerBound), Self.bandRange.upperBound)
            let snapped = (clamped / Self.bandStep).rounded() * Self.bandStep
            return UInt8(Self.eqBaseline + Int((snapped * 2).rounded()))
        }
        guard send(.customEQ, values) else { return false }
        return persist ? saveState() : true
    }

    /// Writes a one-byte setting and (by default) saves it to flash.
    @discardableResult
    public func set(_ command: Command, _ value: UInt8, persist: Bool = true) -> Bool {
        send(command, [value]) && (!persist || saveState())
    }

    @discardableResult
    public func saveState() -> Bool { send(.saveToFlash) }

    /// Requests all settings; the answers arrive in `onReport`.
    public func requestAllSettings() {
        send(.readAudio)
        send(.readUX)
        send(.readWireless)
    }

    // MARK: - HID

    @discardableResult
    public func send(_ command: Command, _ payload: [UInt8] = []) -> Bool {
        guard model?.supports(command) == true else { return false }
        return sendRaw([command.rawValue] + payload)
    }

    @discardableResult
    public func sendRaw(_ payload: [UInt8]) -> Bool {
        guard let device else { return false }
        var packet = [UInt8](repeating: 0, count: Self.packetSize)
        packet[0] = Self.reportID
        for (i, b) in payload.prefix(Self.packetSize - 1).enumerated() { packet[i + 1] = b }
        let result = packet.withUnsafeBufferPointer {
            IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(Self.reportID), $0.baseAddress!, $0.count)
        }
        return result == kIOReturnSuccess
    }

    private func attach(_ dev: IOHIDDevice) {
        guard device == nil else { return }
        device = dev
        model = Model(productID: IOHIDDeviceGetProperty(dev, kIOHIDProductIDKey as CFString) as? Int ?? 0)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(dev, reportBuffer, 128, { ctx, _, _, _, _, report, length in
            guard let ctx else { return }
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            Unmanaged<NovaDevice>.fromOpaque(ctx).takeUnretainedValue().onReport?(bytes)
        }, ctx)
        isConnected = true
        onConnectionChange?(true)
    }

    private func detach(_ dev: IOHIDDevice) {
        guard let device, CFEqual(device, dev) else { return }
        self.device = nil
        model = nil
        isConnected = false
        onConnectionChange?(false)
    }
}
