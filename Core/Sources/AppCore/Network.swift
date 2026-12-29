import Foundation
import Network
import Playback

/// What the system says about the network, together with whether the server answers. The second counts more: a phone can
/// have good internet and still not reach the music.
public final class NetworkWatch: @unchecked Sendable {
    private let monitor: NWPathMonitor?
    private let lock = NSLock()
    private var kind: NetworkState.Kind = .open, reachable = true, wantsOffline = false
    private var handler: (@Sendable () -> Void)?

    /// Without a monitor the state is set by hand, for demos and tests.
    public init(monitored: Bool = true) {
        monitor = monitored ? NWPathMonitor() : nil
        monitor?.pathUpdateHandler = { [weak self] p in self?.set(kind: p.status != .satisfied ? .none : p.isConstrained ? .saving : p.isExpensive ? .metered : .open) }
        monitor?.start(queue: DispatchQueue(label: "needle.network"))
    }
    deinit { monitor?.cancel() }

    public var state: NetworkState { lock.withLock { NetworkState(reachable && !wantsOffline ? kind : .none) } }
    /// Whether there's a network at all, regardless of the server.
    public var hasNetwork: Bool { lock.withLock { kind != .none } }

    public func set(kind k: NetworkState.Kind) { change { kind = k; if k != .none { reachable = true } } }
    public func set(reachable r: Bool) { change { reachable = r } }
    /// Somebody chose to be offline, for instance to save data.
    public func set(offline o: Bool) { change { wantsOffline = o } }
    public func onChange(_ h: @escaping @Sendable () -> Void) { lock.withLock { handler = h } }

    private func change(_ body: () -> Void) {
        lock.lock(); let was = (kind, reachable, wantsOffline); body(); let isNew = was != (kind, reachable, wantsOffline), h = handler; lock.unlock()
        if isNew { h?() }
    }
}
