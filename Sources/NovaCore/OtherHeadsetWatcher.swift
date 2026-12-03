import Foundation
import IOKit.hid

/// Notices SteelSeries Arctis Nova headsets that NovaEQ does not support yet (Nova 7, Nova 5,
/// Nova Pro wired…), so the app can say so instead of looking like nothing is plugged in.
///
/// It only reads the USB product name and ID; it never sends anything to these devices,
/// because each of them speaks a different protocol.
public final class OtherHeadsetWatcher {
    public struct Headset: Hashable, Sendable {
        public let name: String
        public let productID: Int
        public init(name: String, productID: Int) { self.name = name; self.productID = productID }
        /// `1038:12CB`, the id used in issues and in the README
        public var usbID: String { String(format: "%04X:%04X", NovaDevice.vendorID, productID) }
    }

    /// Called on the run loop `start()` was called on, whenever the list changes
    public var onChange: (([Headset]) -> Void)?
    public private(set) var headsets: [Headset] = []

    private let manager: IOHIDManager
    private var byDevice: [ObjectIdentifier: (IOHIDDevice, Headset)] = [:]

    public init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        // every Nova exposes its command interface on the vendor usage page 0xFFC0;
        // matching on it (not on the whole vendor) keeps keyboards and mice out
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: NovaDevice.vendorID,
            kIOHIDPrimaryUsagePageKey: 0xFFC0,
        ] as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, dev in
            guard let ctx else { return }
            Unmanaged<OtherHeadsetWatcher>.fromOpaque(ctx).takeUnretainedValue().added(dev)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, dev in
            guard let ctx else { return }
            Unmanaged<OtherHeadsetWatcher>.fromOpaque(ctx).takeUnretainedValue().removed(dev)
        }, ctx)
    }

    deinit {
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
    }

    public func start() {
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    /// An Arctis Nova that is not one of the supported Nova Pro Wireless base stations
    public static func isUnsupportedNova(name: String, productID: Int) -> Bool {
        !NovaDevice.productIDs.contains(productID) && name.localizedCaseInsensitiveContains("Arctis Nova")
    }

    private func added(_ dev: IOHIDDevice) {
        let pid = IOHIDDeviceGetProperty(dev, kIOHIDProductIDKey as CFString) as? Int ?? 0
        let name = IOHIDDeviceGetProperty(dev, kIOHIDProductKey as CFString) as? String ?? ""
        guard Self.isUnsupportedNova(name: name, productID: pid) else { return }
        byDevice[ObjectIdentifier(dev)] = (dev, Headset(name: name, productID: pid))
        publish()
    }

    private func removed(_ dev: IOHIDDevice) {
        guard byDevice.removeValue(forKey: ObjectIdentifier(dev)) != nil else { return }
        publish()
    }

    private func publish() {
        // one headset can expose several 0xFFC0 interfaces: list it once
        let unique = Array(Set(byDevice.values.map(\.1))).sorted { $0.productID < $1.productID }
        guard unique != headsets else { return }
        headsets = unique
        onChange?(unique)
    }
}
