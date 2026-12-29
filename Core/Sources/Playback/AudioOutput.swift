@preconcurrency import AVFoundation
import Foundation

/// Where decoded sound goes. Everything on it lies on one timeline, so a song that begins where the last one ended
/// follows without a gap.
public protocol AudioOutput: AnyObject, Sendable {
    func enqueue(_ chunk: Chunk, at time: CMTime)
    /// The place on the timeline that's heard now.
    var now: CMTime { get }
    /// Runs or stops the clock, optionally from a given place.
    func setRunning(_ running: Bool, at time: CMTime?)
    /// Takes everything back.
    func flush()
    /// Takes back what comes after a place. False if that's too late.
    func flush(from time: CMTime) async -> Bool
    var volume: Float { get set }
    /// Sends the sound to one device, by the system's id for it. Nil follows the system.
    func route(to device: String?)
    /// Called when the system threw away what was handed over, for instance when headphones were connected.
    func onLost(_ handler: @escaping @Sendable () -> Void)
}

/// The system's renderer for apps that decode for themselves.
public final class RendererOutput: AudioOutput, @unchecked Sendable {
    private let renderer = AVSampleBufferAudioRenderer()
    private let synchronizer = AVSampleBufferRenderSynchronizer()
    private var formats: [Int: CMAudioFormatDescription] = [:]
    private var observers: [NSObjectProtocol] = []

    public init() {
        synchronizer.addRenderer(renderer)
        // The clock starts when told to. needle decides itself how much sound has to be there.
        synchronizer.delaysRateChangeUntilHasSufficientMediaData = false
        // Music stays as it was mixed.
        renderer.allowedAudioSpatializationFormats = []
    }

    deinit { for o in observers { NotificationCenter.default.removeObserver(o) } }

    public func onLost(_ handler: @escaping @Sendable () -> Void) {
        for name in [Notification.Name.AVSampleBufferAudioRendererWasFlushedAutomatically, .AVSampleBufferAudioRendererOutputConfigurationDidChange] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: renderer, queue: nil) { [weak self] _ in
                // A new output alone needs nothing; the renderer follows it.
                if name == .AVSampleBufferAudioRendererWasFlushedAutomatically || self?.renderer.status == .failed { handler() }
            })
        }
    }

    public func enqueue(_ chunk: Chunk, at time: CMTime) {
        guard let format = description(chunk) else { return }
        var sample: CMSampleBuffer?
        CMAudioSampleBufferCreateWithPacketDescriptions(allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil, formatDescription: format,
                                                        sampleCount: chunk.frames, presentationTimeStamp: time, packetDescriptions: nil, sampleBufferOut: &sample)
        guard let sample else { return }
        chunk.samples.withUnsafeBytes { p in
            var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: UInt32(chunk.channels), mDataByteSize: UInt32(p.count), mData: UnsafeMutableRawPointer(mutating: p.baseAddress)))
            // Copies the samples.
            _ = CMSampleBufferSetDataBufferFromAudioBufferList(sample, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, bufferList: &list)
        }
        renderer.enqueue(sample)
    }

    private func description(_ c: Chunk) -> CMAudioFormatDescription? {
        let key = c.rate * 100 + c.channels
        if let f = formats[key] { return f }
        let width = UInt32(4 * c.channels)
        var d = AudioStreamBasicDescription(mSampleRate: Double(c.rate), mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagsNativeFloatPacked, mBytesPerPacket: width,
                                            mFramesPerPacket: 1, mBytesPerFrame: width, mChannelsPerFrame: UInt32(c.channels), mBitsPerChannel: 32, mReserved: 0)
        var f: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &d, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &f)
        formats[key] = f
        return f
    }

    public var now: CMTime { synchronizer.currentTime() }
    public func setRunning(_ running: Bool, at time: CMTime?) {
        if let time { synchronizer.setRate(running ? 1 : 0, time: time) } else { synchronizer.rate = running ? 1 : 0 }
    }
    public func flush() { renderer.flush() }
    public func flush(from time: CMTime) async -> Bool { await withCheckedContinuation { k in renderer.flush(fromSourceTime: time) { k.resume(returning: $0) } } }
    public func route(to device: String?) {
        #if os(macOS)
        renderer.audioOutputDeviceUniqueID = device
        #endif
    }
    public var volume: Float { get { renderer.volume } set { renderer.volume = newValue } }
}
