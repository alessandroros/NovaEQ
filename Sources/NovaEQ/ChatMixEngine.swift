import AudioToolbox
import CoreAudio
import Foundation

/// Software ChatMix, like SteelSeries Sonar does on Windows.
///
/// The Nova Pro Wireless exposes a single output device, so the split is done here with
/// Core Audio process taps (macOS 14.2+), without any driver:
/// - a "chat" tap captures the apps the user marked as chat (Discord, Zoom, …),
/// - a "game" tap captures every other app,
/// both only for audio going to the Arctis, and both muted at the source while tapped.
/// A private aggregate device (the Arctis + the two taps) plays the mix back to the
/// headset with the two gains set by the ChatMix dial.
///
/// `mutedWhenTapped` means the original audio comes back on its own if this engine
/// stops or crashes, so a failure never leaves the headset silent.
@available(macOS 14.2, *)
final class ChatMixEngine {
    enum EngineError: Error { case noDevice, coreAudio(String, OSStatus) }

    /// Bundle ID prefixes of the apps treated as chat (prefix, so helper processes match too)
    var chatBundleIDs: [String] = [] { didSet { if chatBundleIDs != oldValue { refreshProcesses() } } }
    private(set) var isRunning = false

    private var chatTap = AudioObjectID(kAudioObjectUnknown)
    private var gameTap = AudioObjectID(kAudioObjectUnknown)
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var chatDescription: CATapDescription?
    private var gameDescription: CATapDescription?
    private var deviceUID = ""
    private let queue = DispatchQueue(label: "NovaEQ.ChatMix", qos: .userInteractive)
    private var processListener: AudioObjectPropertyListenerBlock?

    /// Gains read by the audio thread (plain stores of aligned Floats are atomic on Apple CPUs)
    private let gains = UnsafeMutablePointer<Float>.allocate(capacity: 4) // target chat, target game, current chat, current game

    init() {
        gains.initialize(repeating: 1, count: 4)
    }

    deinit {
        stop()
        gains.deallocate()
    }

    /// Dial levels 0…100 (100 = full volume)
    func setLevels(game: Int, chat: Int) {
        gains[0] = Self.gain(chat)
        gains[1] = Self.gain(game)
    }

    // MARK: - Lifecycle

    func start() throws {
        guard !isRunning else { return }
        guard let device = Self.arctisDevice(), let uid = Self.string(device, kAudioDevicePropertyDeviceUID) else {
            throw EngineError.noDevice
        }
        deviceUID = uid
        do {
            try build()
            isRunning = true
            listenForProcessChanges()
        } catch {
            teardown()
            throw error
        }
    }

    func stop() {
        guard isRunning || aggregate != kAudioObjectUnknown else { return }
        stopListening()
        teardown()
        isRunning = false
    }

    // MARK: - Building the graph

    private func build() throws {
        let (chat, others) = Self.splitProcesses(chatBundleIDs)

        let chatDesc = CATapDescription(processes: chat, deviceUID: deviceUID, stream: 0)
        let gameDesc = CATapDescription(excludingProcesses: chat + others.ownProcess, deviceUID: deviceUID, stream: 0)
        for (desc, name) in [(chatDesc, "NovaEQ chat"), (gameDesc, "NovaEQ game")] {
            desc.name = name
            desc.isPrivate = true
            desc.muteBehavior = .mutedWhenTapped
        }
        try check("create chat tap", AudioHardwareCreateProcessTap(chatDesc, &chatTap))
        try check("create game tap", AudioHardwareCreateProcessTap(gameDesc, &gameTap))
        chatDescription = chatDesc
        gameDescription = gameDesc

        // The aggregate's inputs are the sub-device's own (the headset mic) followed by
        // the taps in this order, so `render` reads the last two input buffers.
        let config: [String: Any] = [
            kAudioAggregateDeviceNameKey: "NovaEQ ChatMix",
            kAudioAggregateDeviceUIDKey: "io.github.alessandroros.novaeq.chatmix.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceMainSubDeviceKey: deviceUID,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: deviceUID]],
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [
                [kAudioSubTapUIDKey: chatDesc.uuid.uuidString, kAudioSubTapDriftCompensationKey: true],
                [kAudioSubTapUIDKey: gameDesc.uuid.uuidString, kAudioSubTapDriftCompensationKey: true],
            ],
        ]
        try check("create aggregate device", AudioHardwareCreateAggregateDevice(config as CFDictionary, &aggregate))

        let gains = self.gains
        try check("create IO proc", AudioDeviceCreateIOProcIDWithBlock(&procID, aggregate, queue) { _, input, _, output, _ in
            Self.render(input: input, output: output, gains: gains)
        })
        try check("start IO", AudioDeviceStart(aggregate, procID))
    }

    private func teardown() {
        if aggregate != kAudioObjectUnknown {
            if let procID {
                AudioDeviceStop(aggregate, procID)
                AudioDeviceDestroyIOProcID(aggregate, procID)
            }
            AudioHardwareDestroyAggregateDevice(aggregate)
        }
        for tap in [chatTap, gameTap] where tap != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tap)
        }
        procID = nil
        aggregate = AudioObjectID(kAudioObjectUnknown)
        chatTap = AudioObjectID(kAudioObjectUnknown)
        gameTap = AudioObjectID(kAudioObjectUnknown)
        chatDescription = nil
        gameDescription = nil
    }

    // MARK: - Real-time mixing

    /// Runs on the audio thread: no allocation, no locks.
    /// Input = [headset mic…, chat tap, game tap]; output = the Arctis stereo stream.
    private static func render(input: UnsafePointer<AudioBufferList>, output: UnsafeMutablePointer<AudioBufferList>,
                               gains: UnsafeMutablePointer<Float>) {
        let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        let outputs = UnsafeMutableAudioBufferListPointer(output)
        guard inputs.count >= 2, let out = outputs.first, let outData = out.mData else { return }
        let chat = inputs[inputs.count - 2], game = inputs[inputs.count - 1]

        let outSamples = Int(out.mDataByteSize) / MemoryLayout<Float>.size
        let dst = outData.assumingMemoryBound(to: Float.self)
        let chatSrc = chat.mData?.assumingMemoryBound(to: Float.self)
        let gameSrc = game.mData?.assumingMemoryBound(to: Float.self)
        let chatSamples = Int(chat.mDataByteSize) / MemoryLayout<Float>.size
        let gameSamples = Int(game.mDataByteSize) / MemoryLayout<Float>.size

        // ramp the gains across the buffer so turning the dial never clicks
        let startChat = gains[2], startGame = gains[3]
        let endChat = gains[0], endGame = gains[1]
        let n = max(outSamples, 1)
        for i in 0..<outSamples {
            let t = Float(i) / Float(n)
            var v: Float = 0
            if let chatSrc, i < chatSamples { v += chatSrc[i] * (startChat + (endChat - startChat) * t) }
            if let gameSrc, i < gameSamples { v += gameSrc[i] * (startGame + (endGame - startGame) * t) }
            dst[i] = v
        }
        gains[2] = endChat
        gains[3] = endGame
        // any further output buffers stay silent
        for i in 1..<outputs.count where outputs[i].mData != nil {
            memset(outputs[i].mData, 0, Int(outputs[i].mDataByteSize))
        }
    }

    /// Dial level → linear gain, on a squared curve so the dial feels even to the ear
    static func gain(_ level: Int) -> Float {
        let x = Float(min(max(level, 0), 100)) / 100
        return x * x
    }

    // MARK: - Following apps that start and quit

    private func listenForProcessChanges() {
        var address = Self.address(kAudioHardwarePropertyProcessObjectList)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.refreshProcesses() }
        processListener = block
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, block)
    }

    private func stopListening() {
        guard let block = processListener else { return }
        var address = Self.address(kAudioHardwarePropertyProcessObjectList)
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, block)
        processListener = nil
    }

    /// Updates both taps in place when chat apps start, quit or the list changes
    private func refreshProcesses() {
        guard isRunning, let chatDesc = chatDescription, let gameDesc = gameDescription else { return }
        let (chat, others) = Self.splitProcesses(chatBundleIDs)
        let gameExcluded = chat + others.ownProcess
        guard chatDesc.processes != chat || gameDesc.processes != gameExcluded else { return }
        chatDesc.processes = chat
        gameDesc.processes = gameExcluded
        for (tap, desc) in [(chatTap, chatDesc), (gameTap, gameDesc)] {
            var address = Self.address(kAudioTapPropertyDescription)
            var ref: CATapDescription = desc
            let status = withUnsafeMutablePointer(to: &ref) {
                AudioObjectSetPropertyData(tap, &address, 0, nil, UInt32(MemoryLayout<CATapDescription>.size), $0)
            }
            if status != noErr { NSLog("NovaEQ: ChatMix tap update failed (\(status))") }
        }
    }

    // MARK: - Core Audio helpers

    private struct Others { var ownProcess: [AudioObjectID] }

    /// Process objects of the chat apps, plus NovaEQ's own (never tapped: it plays the mix)
    private static func splitProcesses(_ chatIDs: [String]) -> ([AudioObjectID], Others) {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        var chat: [AudioObjectID] = [], own: [AudioObjectID] = []
        for process in objectList(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList) {
            var pid: pid_t = 0
            var size = UInt32(MemoryLayout<pid_t>.size)
            var address = address(kAudioProcessPropertyPID)
            AudioObjectGetPropertyData(process, &address, 0, nil, &size, &pid)
            if pid == ownPID { own.append(process); continue }
            guard let bundle = string(process, kAudioProcessPropertyBundleID), !bundle.isEmpty else { continue }
            if chatIDs.contains(where: { bundle == $0 || bundle.hasPrefix($0 + ".") }) { chat.append(process) }
        }
        return (chat, Others(ownProcess: own))
    }

    /// The Arctis Nova Pro Wireless output device, if macOS sees it
    static func arctisDevice() -> AudioObjectID? {
        objectList(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDevices).first { device in
            guard let name = string(device, kAudioObjectPropertyName), name.contains("Arctis Nova Pro") else { return false }
            var address = address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput)
            var size: UInt32 = 0
            return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func objectList(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> [AudioObjectID] {
        var address = address(selector)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &list) == noErr else { return [] }
        return list
    }

    private static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private func check(_ step: String, _ status: OSStatus) throws {
        if status != noErr { throw EngineError.coreAudio(step, status) }
    }
}
