import AVFoundation
import Foundation

public struct OutputChoice: Sendable, Equatable, Identifiable {
    public var id: String, name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
}

#if os(macOS)
import CoreAudio

/// The Mac's current output. Reads its name and rate, and can set the rate to the song's while it plays.
public final class OutputDevice: @unchecked Sendable {
    private let queue = DispatchQueue(label: "needle.output")
    private var before: (device: AudioDeviceID, rate: Double)?
    private let lock = NSLock()
    private var _chosen: String?
    /// The id of the device needle plays on. Nil follows the system.
    public var chosen: String? { get { lock.withLock { _chosen } } set { restore(); lock.withLock { _chosen = newValue } } }
    public init() {}

    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static func get<T>(_ id: AudioObjectID, _ s: AudioObjectPropertySelector, _ zero: T) -> T? {
        var a = address(s), v = zero, n = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &v) { AudioObjectGetPropertyData(id, &a, 0, nil, &n, $0) } == noErr ? v : nil
    }
    /// Everything sound can go to now.
    public var all: [OutputChoice] {
        var a = Self.address(kAudioHardwarePropertyDevices), n: UInt32 = 0
        AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n)
        var ids = [AudioDeviceID](repeating: 0, count: Int(n) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n, &ids) == noErr else { return [] }
        return ids.compactMap { d in
            var streams = Self.address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput), size: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(d, &streams, 0, nil, &size) == noErr, size > 0, Self.get(d, kAudioDevicePropertyIsHidden, UInt32(0)) != 1,
                  let id = Self.text(d, kAudioDevicePropertyDeviceUID), let name = Self.text(d, kAudioObjectPropertyName) else { return nil }
            return OutputChoice(id: id, name: name)
        }
    }
    private static func text(_ d: AudioDeviceID, _ s: AudioObjectPropertySelector) -> String? {
        var a = address(s), n = UInt32(MemoryLayout<Unmanaged<CFString>?>.size), t: Unmanaged<CFString>?
        return AudioObjectGetPropertyData(d, &a, 0, nil, &n, &t) == noErr ? t?.takeRetainedValue() as String? : nil
    }
    private static func device(_ uid: String) -> AudioDeviceID? {
        var a = address(kAudioHardwarePropertyTranslateUIDToDevice), n = UInt32(MemoryLayout<AudioDeviceID>.size), d = AudioDeviceID(0), id = uid as CFString
        let r = withUnsafeMutablePointer(to: &id) { AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, UInt32(MemoryLayout<CFString>.size), $0, &n, &d) }
        return r == noErr && d != 0 ? d : nil
    }
    private var used: AudioDeviceID? { chosen.flatMap(Self.device) ?? Self.current }
    private static var current: AudioDeviceID? { Self.get(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, AudioDeviceID(0)).flatMap { $0 == 0 ? nil : $0 } }

    public var info: OutputInfo? {
        guard let d = used else { return nil }
        let kind: OutputInfo.Kind = switch Self.get(d, kAudioDevicePropertyTransportType, UInt32(0)) ?? 0 {
        case kAudioDeviceTransportTypeBuiltIn: .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
        case kAudioDeviceTransportTypeAirPlay: .airPlay
        case kAudioDeviceTransportTypeUSB, kAudioDeviceTransportTypeThunderbolt, kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: .wired
        default: .other
        }
        return OutputInfo(name: Self.text(d, kAudioObjectPropertyName) ?? "Output", kind: kind, rate: Self.get(d, kAudioDevicePropertyNominalSampleRate, 0.0).map { Int($0) })
    }

    /// Sets the device to the rate if it can, and remembers what it was.
    public func match(_ rate: Int) {
        queue.async { [self] in
            guard let d = used, let now = Self.get(d, kAudioDevicePropertyNominalSampleRate, 0.0), Int(now) != rate else { return }
            var a = Self.address(kAudioDevicePropertyAvailableNominalSampleRates), n: UInt32 = 0
            AudioObjectGetPropertyDataSize(d, &a, 0, nil, &n)
            var ranges = [AudioValueRange](repeating: .init(), count: Int(n) / MemoryLayout<AudioValueRange>.size)
            AudioObjectGetPropertyData(d, &a, 0, nil, &n, &ranges)
            guard ranges.contains(where: { $0.mMinimum <= Double(rate) && Double(rate) <= $0.mMaximum }) else { return }
            if before?.device != d { restoreNow(); before = (d, now) }
            Self.set(d, Double(rate))
        }
    }

    /// Gives the device back as it was.
    public func restore() { queue.sync { restoreNow() } }
    private func restoreNow() { if let b = before { Self.set(b.device, b.rate); before = nil } }
    private static func set(_ d: AudioDeviceID, _ rate: Double) {
        var a = address(kAudioDevicePropertyNominalSampleRate), r = rate
        AudioObjectSetPropertyData(d, &a, 0, nil, UInt32(MemoryLayout<Double>.size), &r)
    }

    public func watch(_ handler: @escaping @Sendable () -> Void) {
        for s in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDevices] {
            var a = Self.address(s)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, queue) { _, _ in handler() }
        }
    }
}
#else
/// The phone's or tablet's current output, and the audio session around it.
public final class OutputDevice: @unchecked Sendable {
    private var tokens: [NSObjectProtocol] = []
    public init() {}

    public var info: OutputInfo? {
        let s = AVAudioSession.sharedInstance()
        guard let o = s.currentRoute.outputs.first else { return nil }
        let kind: OutputInfo.Kind = switch o.portType {
        case .builtInSpeaker, .builtInReceiver: .builtIn
        case .bluetoothA2DP, .bluetoothLE, .bluetoothHFP: .bluetooth
        case .airPlay: .airPlay
        case .headphones, .usbAudio, .lineOut, .HDMI, .thunderbolt: .wired
        default: .other
        }
        return OutputInfo(name: o.portName, kind: kind, rate: kind == .airPlay || kind == .bluetooth ? nil : Int(s.sampleRate))
    }

    /// The system takes this as a wish; USB converters usually follow, the speaker doesn't.
    public func match(_ rate: Int) { try? AVAudioSession.sharedInstance().setPreferredSampleRate(Double(rate)) }
    public func restore() {}

    public func watch(_ handler: @escaping @Sendable () -> Void) {
        tokens.append(NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { _ in handler() })
    }
}
#endif
