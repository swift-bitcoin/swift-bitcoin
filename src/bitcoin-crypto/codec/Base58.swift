import Crypto

/// Length of checksum appended to Base58Check encoded strings.
private let checksumLength = 4

private let alphabet = Array("123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz".utf8)
private let lookup: [Int8] = [
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    -1, 0, 1, 2, 3, 4, 5, 6, 7, 8, -1, -1, -1, -1, -1, -1,
    -1, 9, 10, 11, 12, 13, 14, 15, 16, -1, 17, 18, 19, 20, 21, -1,
    22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, -1, -1, -1, -1, -1,
    -1, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, -1, 44, 45, 46,
    47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
]

/// Produces checksumed Base58 strings used for legacy Bitcoin addresses.
public struct Base58Encoder: Sendable {
    public init(withChecksum: Bool = true) {
        self.withChecksum = withChecksum
    }

    public let withChecksum: Bool

    public func encode(_ data: Span<UInt8>) -> String {
        guard withChecksum else { return base58Encode(data) }
        var checksumed = [UInt8](data.bytes)
        checksumed.append(contentsOf: calculateChecksum(data))
        return base58Encode(checksumed.span)
    }

    public func encode(_ data: [UInt8]) -> String {
        encode(data.span)
    }
}

/// Decodes raw data from Base58 strings.
public struct Base58Decoder: Sendable {
    public init(withChecksum: Bool = true) {
        self.withChecksum = withChecksum
    }

    public let withChecksum: Bool

    public func decode(_ string: String) -> [UInt8]? {
        guard let data = base58Decode(string) else {
            return nil
        }
        guard withChecksum else {
            return data
        }
        guard data.count >= checksumLength else {
            return nil
        }
        let checksum = data.suffix(checksumLength)
        let payload = Array(data.prefix(upTo: data.count - checksumLength))
        let expectedChecksum = calculateChecksum(payload.span)
        guard checksum.elementsEqual(expectedChecksum) else {
            return nil
        }
        return payload
    }
}

private func base58Encode(_ bytes: Span<UInt8>) -> String {
    var b58 = [UInt8](repeating: 0, count: bytes.count * 138 / 100 + 1)
    var length = 0

    for byte in bytes {
        var i = 0
        var carry = UInt(byte)
        while i < b58.count && (carry != 0 || i < length) {
            let idx = b58.count - 1 - i
            carry += 256 * UInt(b58[idx])
            b58[idx] = UInt8(carry % 58)
            carry /= 58
            i += 1
        }

        assert(carry == 0)
        length = i
    }

    var leadingZeros = 0
    while leadingZeros < bytes.count && bytes[leadingZeros] == 0 { leadingZeros += 1 }
    var data = [UInt8](repeating: alphabet[0], count: leadingZeros)
    data.append(contentsOf: b58.suffix(length).lazy.map { alphabet[Int($0)] })
    return String(decoding: data, as: UTF8.self)
}

private func base58Decode(_ string: String) -> [UInt8]? {
    var b256 = [UInt8](repeating: 0, count: string.count * 733 / 1000 + 1)
    var length = 0

    guard string.allSatisfy(\.isASCII) else {
        return nil
    }
    let byteString = Array(string.utf8)

    for char in byteString {
        let alphabetIndex = lookup[Int(char)]
        guard alphabetIndex != -1 else {
            return nil
        }

        var i = 0
        var carry = UInt(alphabetIndex)
        while i < b256.count && (carry != 0 || i < length) {
            let idx = b256.count - 1 - i
            carry += 58 * UInt(b256[idx])
            b256[idx] = UInt8(carry % 256)
            carry /= 256
            i += 1
        }

        assert(carry == 0)
        length = i
    }

    let bytes = b256.suffix(length)
    return [UInt8](repeating: 0, count: byteString.prefix { $0 == alphabet[0] }.count) + bytes
}

private func calculateChecksum(_ data: Span<UInt8>) -> [UInt8] {
    Array(SHA256d.hash(bytes: data.bytes).prefix(checksumLength))
}
