import AVFoundation

enum FLAC {
    /// Grows a FLAC file to a size with padding blocks, which every reader skips.
    static func pad(_ file: Data, to size: Int) -> Data {
        // "fLaC", then the stream info block: four bytes of header and 34 of content.
        let after = 42
        var extra = size - file.count
        guard extra >= 4, file.count > after else { return file }
        var out = Data(file.prefix(after))
        let infoWasLast = out[4] & 0x80 != 0
        out[4] &= 0x7f
        while extra >= 4 {
            var n = min(extra - 4, 0xff_ffff)
            // A rest smaller than a header could not be filled.
            if (1..<4).contains(extra - 4 - n) { n -= 4 }
            extra -= 4 + n
            out.append(contentsOf: [extra < 4 && infoWasLast ? 0x81 : 0x01, UInt8(n >> 16), UInt8(n >> 8 & 0xff), UInt8(n & 0xff)])
            out.append(Data(count: n))
        }
        out.append(file.dropFirst(after))
        return out
    }
}

/// AAC packets, each behind the seven-byte header that lets a stream be read from any point.
enum ADTS {
    static func file(_ spec: AudioSpec, offset: Double, bitRate: Int, size: Int?) throws -> Data {
        let (made, _) = try AudioFiles.packets(spec, offset: offset, id: kAudioFormatMPEG4AAC, framesPerPacket: 1024, bitRate: bitRate)
        var spare = max(0, (size ?? 0) - made.packets.reduce(0) { $0 + $1.count + 7 })
        var out = Data(capacity: size ?? 0)
        for (i, packet) in made.packets.enumerated() {
            // Filler goes inside the frames, behind the packet's end mark, where decoders don't look.
            let share = spare / (made.packets.count - i)
            let filler = min(share, 8_191 - 7 - packet.count)
            spare -= filler
            let length = 7 + packet.count + filler
            // AAC LC, 48 kHz (index 3), two channels, no checksum.
            out.append(contentsOf: [0xff, 0xf1, 0x4c, 0x80 | UInt8(length >> 11), UInt8(length >> 3 & 0xff), UInt8(length & 7) << 5 | 0x1f, 0xfc])
            out.append(packet)
            out.append(Data(count: filler))
        }
        return out
    }
}

/// An Ogg Opus file as RFC 7845 describes it.
enum OggOpus {
    static func file(_ spec: AudioSpec, offset: Double, bitRate: Int, size: Int?) throws -> Data {
        let (made, frames) = try AudioFiles.packets(spec, offset: offset, id: kAudioFormatOpus, framesPerPacket: 960, bitRate: bitRate)
        let serial = UInt32(truncatingIfNeeded: spec.melody)
        var head = Data("OpusHead".utf8)
        head.append(contentsOf: [1, 2])
        head.append(little: UInt16(made.priming))
        head.append(little: UInt32(48_000))
        head.append(contentsOf: [0, 0, 0])
        var tags = Data("OpusTags".utf8)
        tags.append(little: UInt32(6))
        tags.append(Data("needle".utf8))
        tags.append(little: UInt32(0))

        var audio = Pages(serial: serial, next: 0)
        var done = 0
        for chunk in stride(from: 0, to: made.packets.count, by: 50) {
            let packets = made.packets[chunk..<min(chunk + 50, made.packets.count)]
            done += packets.count
            let last = done == made.packets.count
            // The last page's position is where the song ends, which trims the encoder's tail.
            audio.page(packets: Array(packets), granule: last ? UInt64(made.priming + frames) : UInt64(done * 960), flags: last ? 4 : 0)
        }

        func assemble(padding: Int) -> Data {
            var pages = Pages(serial: serial, next: 0)
            pages.page(packets: [head], granule: 0, flags: 2)
            pages.long(tags + Data(count: padding))
            // The audio pages were numbered from zero, so they are numbered again here.
            audio.renumber(from: pages.next)
            return pages.data + audio.data
        }
        let plain = assemble(padding: 0)
        guard let size, size > plain.count else { return plain }
        // Padding costs a little more than itself in page headers, so aim, measure and correct.
        var padding = size - plain.count
        for _ in 0..<4 {
            let out = assemble(padding: padding)
            if out.count == size { return out }
            padding += size - out.count
        }
        return assemble(padding: padding)
    }

    private struct Pages {
        let serial: UInt32
        var next: UInt32
        var data = Data()
        private var offsets: [Int] = []

        init(serial: UInt32, next: UInt32) { self.serial = serial; self.next = next }

        mutating func page(packets: [Data], granule: UInt64, flags: UInt8) {
            var lacing: [UInt8] = []
            for p in packets {
                lacing += repeatElement(255, count: p.count / 255)
                lacing.append(UInt8(p.count % 255))
            }
            write(lacing: lacing, body: packets.reduce(into: Data()) { $0.append($1) }, granule: granule, flags: flags)
        }

        /// One packet that may need several pages.
        mutating func long(_ packet: Data) {
            var lacing = [UInt8](repeating: 255, count: packet.count / 255)
            lacing.append(UInt8(packet.count % 255))
            var at = 0, byte = 0
            while at < lacing.count {
                let part = Array(lacing[at..<min(at + 255, lacing.count)])
                let count = part.reduce(0) { $0 + Int($1) }
                let ends = at + part.count == lacing.count
                write(lacing: part, body: packet.subdata(in: byte..<byte + count), granule: ends ? 0 : .max, flags: at > 0 ? 1 : 0)
                at += part.count
                byte += count
            }
        }

        private mutating func write(lacing: [UInt8], body: Data, granule: UInt64, flags: UInt8) {
            var page = Data("OggS".utf8)
            page.append(contentsOf: [0, flags])
            page.append(little: granule)
            page.append(little: serial)
            page.append(little: next)
            page.append(little: UInt32(0))
            page.append(UInt8(lacing.count))
            page.append(contentsOf: lacing)
            page.append(body)
            Self.seal(&page)
            offsets.append(data.count)
            data.append(page)
            next += 1
        }

        mutating func renumber(from first: UInt32) {
            var out = Data(capacity: data.count)
            for (i, start) in offsets.enumerated() {
                var page = data.subdata(in: start..<(i + 1 < offsets.count ? offsets[i + 1] : data.count))
                var number = Data()
                number.append(little: first + UInt32(i))
                page.replaceSubrange(18..<22, with: number)
                page.replaceSubrange(22..<26, with: Data(count: 4))
                Self.seal(&page)
                out.append(page)
            }
            data = out
        }

        private static let table: [UInt32] = (0..<256).map { i in
            (0..<8).reduce(UInt32(i) << 24) { c, _ in c & 0x8000_0000 != 0 ? c << 1 ^ 0x04c1_1db7 : c << 1 }
        }

        /// Writes the checksum of a page whose checksum field is still zero.
        private static func seal(_ page: inout Data) {
            var crc: UInt32 = 0
            page.withUnsafeBytes { bytes in
                table.withUnsafeBufferPointer { t in
                    for b in bytes { crc = crc << 8 ^ t[Int(UInt8(truncatingIfNeeded: crc >> 24) ^ b)] }
                }
            }
            var sum = Data()
            sum.append(little: crc)
            page.replaceSubrange(22..<26, with: sum)
        }
    }
}

extension Data {
    mutating func append<T: FixedWidthInteger>(little value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
