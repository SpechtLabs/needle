import AVFoundation
import Foundation
#if os(macOS)
import CoreAudio

/// The Mac's current output. Reads its name and rate, and can set the rate to the song's while it plays.
public final class OutputDevice: @unchecked Sendable {
    private let queue = DispatchQueue(label: "needle.output")
    private var before: (device: AudioDeviceID, rate: Double)?
    private var onChange: (@Sendable () -> Void)?
    public init() {}

    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static func get<T>(_ id: AudioObjectID, _ s: AudioObjectPropertySelector, _ zero: T) -> T? {
        var a = address(s), v = zero, n = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &v) { AudioObjectGetPropertyData(id, &a, 0, nil, &n, $0) } == noErr ? v : nil
    }
    private static var current: AudioDeviceID? { Self.get(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, AudioDeviceID(0)).flatMap { $0 == 0 ? nil : $0 } }

    public var info: OutputInfo? {
        guard let d = Self.current else { return nil }
        var a = Self.address(kAudioObjectPropertyName), n = UInt32(MemoryLayout<Unmanaged<CFString>?>.size), name: Unmanaged<CFString>?
        AudioObjectGetPropertyData(d, &a, 0, nil, &n, &name)
        let kind: OutputInfo.Kind = switch Self.get(d, kAudioDevicePropertyTransportType, UInt32(0)) ?? 0 {
        case kAudioDeviceTransportTypeBuiltIn: .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
        case kAudioDeviceTransportTypeAirPlay: .airPlay
        case kAudioDeviceTransportTypeUSB, kAudioDeviceTransportTypeThunderbolt, kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: .wired
        default: .other
        }
        return OutputInfo(name: name?.takeRetainedValue() as String? ?? "Output", kind: kind, rate: Self.get(d, kAudioDevicePropertyNominalSampleRate, 0.0).map { Int($0) })
    }

    /// Sets the device to the rate if it can, and remembers what it was.
    public func match(_ rate: Int) {
        queue.async { [self] in
            guard let d = Self.current, let now = Self.get(d, kAudioDevicePropertyNominalSampleRate, 0.0), Int(now) != rate else { return }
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
        onChange = handler
        var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, queue) { _, _ in handler() }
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
