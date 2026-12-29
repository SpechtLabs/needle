import Foundation

/// Makes each file when it is first asked for and keeps the recent ones.
actor AudioStore {
    struct Key: Hashable, Sendable {
        var spec: AudioSpec
        /// Nil for the original.
        var transcode: AudioSpec.Format?
        var offset = 0
        var bitRate = 0
    }

    private var files: [Key: Task<Data, any Error>] = [:]
    private var order: [Key] = []
    private var sizes: [Key: Int] = [:]
    private let limit = 200 << 20

    func data(_ key: Key) async throws -> Data {
        let task = files[key] ?? Task.detached {
            if let format = key.transcode {
                try AudioFiles.transcode(key.spec, to: format, offset: Double(key.offset), bitRate: key.bitRate)
            } else {
                try AudioFiles.original(key.spec)
            }
        }
        files[key] = task
        order.removeAll { $0 == key }
        order.append(key)
        let data = try await task.value
        sizes[key] = data.count
        while sizes.values.reduce(0, +) > limit, order.count > 1 {
            let old = order.removeFirst()
            files[old] = nil
            sizes[old] = nil
        }
        return data
    }
}
