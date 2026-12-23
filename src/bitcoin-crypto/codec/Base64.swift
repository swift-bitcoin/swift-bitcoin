/// Minimal Base64 encoder/decoder for byte arrays.
package enum Base64 {
    private static let encodeTable: [UInt8] = Array(
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)
    private static let padding: UInt8 = UInt8(ascii: "=")

    package static func encode(_ bytes: [UInt8]) -> String {
        encodeSpan(bytes.span)
    }

    package static func encode(_ bytes: Span<UInt8>) -> String {
        encodeSpan(bytes)
    }

    private static func encodeSpan(_ bytes: Span<UInt8>) -> String {
        guard bytes.count > 0 else { return "" }

        var out = [UInt8]()
        out.reserveCapacity(((bytes.count + 2) / 3) * 4)

        var i = 0
        while i < bytes.count {
            let b0 = Int(bytes[i])
            let b1 = i + 1 < bytes.count ? Int(bytes[i + 1]) : 0
            let b2 = i + 2 < bytes.count ? Int(bytes[i + 2]) : 0

            let n = (b0 << 16) | (b1 << 8) | b2
            out.append(encodeTable[(n >> 18) & 0x3f])
            out.append(encodeTable[(n >> 12) & 0x3f])
            out.append(i + 1 < bytes.count ? encodeTable[(n >> 6) & 0x3f] : padding)
            out.append(i + 2 < bytes.count ? encodeTable[n & 0x3f] : padding)

            i += 3
        }
        return String(decoding: out, as: UTF8.self)
    }

    package static func decode(_ string: String) -> [UInt8]? {
        let bytes = Array(string.utf8)
        guard !bytes.isEmpty else { return [] }
        guard bytes.count % 4 == 0 else { return nil }

        func value(_ b: UInt8) -> Int? {
            switch b {
            case UInt8(ascii: "A")...UInt8(ascii: "Z"): return Int(b - UInt8(ascii: "A"))
            case UInt8(ascii: "a")...UInt8(ascii: "z"): return Int(b - UInt8(ascii: "a")) + 26
            case UInt8(ascii: "0")...UInt8(ascii: "9"): return Int(b - UInt8(ascii: "0")) + 52
            case UInt8(ascii: "+"): return 62
            case UInt8(ascii: "/"): return 63
            case padding: return -1
            default: return nil
            }
        }

        var out: [UInt8] = []
        out.reserveCapacity((bytes.count / 4) * 3)

        var i = 0
        while i < bytes.count {
            guard
                let v0 = value(bytes[i]), v0 >= 0,
                let v1 = value(bytes[i + 1]), v1 >= 0,
                let v2 = value(bytes[i + 2]),
                let v3 = value(bytes[i + 3])
            else { return nil }

            let n = (v0 << 18) | (v1 << 12) | (max(v2, 0) << 6) | max(v3, 0)
            out.append(UInt8((n >> 16) & 0xff))

            if v2 == -1 {
                // "==" padding: only valid at end and only 1 byte produced
                guard v3 == -1, i + 4 == bytes.count else { return nil }
            } else {
                out.append(UInt8((n >> 8) & 0xff))
                if v3 == -1 {
                    guard i + 4 == bytes.count else { return nil }
                } else {
                    out.append(UInt8(n & 0xff))
                }
            }
            i += 4
        }
        return out
    }
}
