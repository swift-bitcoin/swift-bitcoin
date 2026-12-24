private let gen: [UInt32] = [0x3b6a_57b2, 0x2650_8e6d, 0x1ea1_19fa, 0x3d42_33dd, 0x2a14_62b3]

/// Bech32 checksum delimiter
private let checksumMarker: Character = "1"

/// Bech32 character set for encoding
private let encCharset: [UInt8] = Array("qpzry9x8gf2tvdw0s3jn54khce6mua7l".utf8)

/// Bech32 character set for decoding
private let decCharset: [Int8] = [
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
    15, -1, 10, 17, 21, 20, 26, 30, 7, 5, -1, -1, -1, -1, -1, -1,
    -1, 29, -1, 24, 13, 25, 9, 8, 23, -1, 18, 22, 31, 27, 19, -1,
    1, 0, 3, 16, 11, 28, 12, 14, 6, 4, 2, -1, -1, -1, -1, -1,
    -1, 29, -1, 24, 13, 25, 9, 8, 23, -1, 18, 22, 31, 27, 19, -1,
    1, 0, 3, 16, 11, 28, 12, 14, 6, 4, 2, -1, -1, -1, -1, -1,
]

/// The Bech32 and Bech32m encodings of BIP173 and BIP350, which segwit addresses use.
///
/// A Bech32 string is a human-readable part, such as `bc` or `tb`, the separator `1`, then 5-bit values written with
/// a 32-character alphabet, and a six-character checksum that covers both parts and catches typing mistakes. Segwit
/// version 0 addresses use ``Variant/bech32``; taproot and later versions use ``Variant/bech32m``.
///
/// The values are 5-bit groups, not bytes: regroup bytes into 5-bit values before encoding, and back after decoding.
public enum Bech32 {
    /// The checksum variant.
    public enum Variant: Equatable, Hashable, Sendable, CustomStringConvertible {
        /// The original checksum of BIP173, for segwit version 0 addresses.
        case bech32
        /// The checksum of BIP350, for segwit version 1 (taproot) addresses and later.
        case bech32m

        /// The variant's name: `bech32` or `bech32m`.
        public var description: String {
            switch self {
            case .bech32: "bech32"
            case .bech32m: "bech32m"
            }
        }

        var constant: UInt32 {
            switch self {
            case .bech32: 1
            case .bech32m: 0x2bc8_30a3
            }
        }
    }

    /// The parts of a decoded Bech32 string.
    public struct Decoded: Equatable, Hashable, Sendable {
        /// The human-readable part, in lowercase.
        public let humanReadablePart: String
        /// The 5-bit values between the separator and the checksum.
        public let values: [UInt8]
        /// The variant whose checksum the string has.
        public let variant: Variant
    }

    /// An error that occurs when encoding or decoding a Bech32 string.
    public enum Error: Swift.Error, Equatable, Sendable, CustomStringConvertible {
        /// When encoding, a value that doesn't fit in 5 bits.
        case invalidValue(UInt8)
        /// When encoding, a human-readable part that's empty or has characters other than printable ASCII without
        /// uppercase letters.
        case invalidHumanReadablePart
        /// The string is longer than the 90 characters BIP173 allows.
        case stringLengthExceeded
        /// The string has a character outside printable ASCII.
        case nonPrintableCharacter
        /// The string mixes uppercase and lowercase letters.
        case invalidCase
        /// The string has no `1` separator.
        case noChecksumMarker
        /// The human-readable part is empty.
        case incorrectHrpSize
        /// The string is too short to hold a checksum after the separator.
        case incorrectChecksumSize
        /// The data part has a character outside the Bech32 alphabet.
        case invalidCharacter
        /// The checksum doesn't match, or isn't the requested variant's.
        case checksumMismatch

        public var description: String {
            switch self {
            case .invalidValue(let value): "Value \(value) doesn't fit in 5 bits"
            case .invalidHumanReadablePart: "Human-readable part is empty or has invalid characters"
            case .stringLengthExceeded: "Input string is too long"
            case .nonPrintableCharacter: "Non printable character in input string"
            case .invalidCase: "String contains mixed case characters"
            case .noChecksumMarker: "Checksum delimiter not found"
            case .incorrectHrpSize: "Human-readable part is empty"
            case .incorrectChecksumSize: "Checksum size too low"
            case .invalidCharacter: "Invalid character met on decoding"
            case .checksumMismatch: "Checksum doesn't match"
            }
        }
    }

    /// Encodes 5-bit values after a human-readable part.
    ///
    /// - Parameters:
    ///   - humanReadablePart: The human-readable part, such as `bc` for mainnet segwit addresses: printable ASCII
    ///     without uppercase letters.
    ///   - values: The values to encode, each below 32.
    ///   - variant: The checksum variant.
    /// - Returns: The Bech32 string, in lowercase. Its uppercase form is equally valid, and denser in QR codes.
    /// - Throws: ``Error/invalidValue(_:)`` for a value of 32 or more, and ``Error/invalidHumanReadablePart`` for a
    ///   human-readable part that's empty or has invalid characters.
    public static func encode(
        humanReadablePart: String, values: some Collection<UInt8>, variant: Variant
    ) throws(Error) -> String {
        try encode(humanReadablePart: humanReadablePart, values: Array(values).span, variant: variant)
    }

    package static func encode(
        humanReadablePart hrp: String, values: Span<UInt8>, variant: Variant
    ) throws(Error) -> String {
        guard !hrp.isEmpty, hrp.utf8.allSatisfy({ (33...126).contains($0) && !(65...90).contains($0) }) else {
            throw .invalidHumanReadablePart
        }
        for value in values where value > 31 {
            throw .invalidValue(value)
        }
        let checksum = createChecksum(hrp: hrp, values: values, variant: variant)
        var ret = Array(hrp.utf8)
        ret.append(UInt8(ascii: "1"))
        ret.reserveCapacity(ret.count + values.count + checksum.count)
        for i in values { ret.append(encCharset[Int(i)]) }
        for i in checksum { ret.append(encCharset[Int(i)]) }
        return String(decoding: ret, as: UTF8.self)
    }

    /// Decodes a Bech32 or Bech32m string of at most 90 characters, in lowercase or uppercase.
    ///
    /// - Parameters:
    ///   - string: The string to decode.
    ///   - variant: The checksum variant the string must have, or `nil` to accept either and report which one it has
    ///     in ``Decoded/variant``.
    /// - Returns: The human-readable part, in lowercase, the values and the variant.
    /// - Throws: An ``Error`` that says what's wrong with the string.
    public static func decode(_ string: String, variant: Variant? = nil) throws(Error) -> Decoded {
        let strBytes = Array(string.utf8)
        guard strBytes.count <= 90 else {
            throw .stringLengthExceeded
        }
        var lower = false
        var upper = false
        for c in strBytes {
            // printable range
            if c < 33 || c > 126 {
                throw .nonPrintableCharacter
            }
            // 'a' to 'z'
            if c >= 97 && c <= 122 {
                lower = true
            }
            // 'A' to 'Z'
            if c >= 65 && c <= 90 {
                upper = true
            }
        }
        if lower && upper {
            throw .invalidCase
        }
        guard let pos = string.lastIndex(of: checksumMarker) else {
            throw .noChecksumMarker
        }
        let intPos: Int = string.distance(from: string.startIndex, to: pos)
        guard intPos >= 1 else {
            throw .incorrectHrpSize
        }
        guard intPos + 7 <= string.count else {
            throw .incorrectChecksumSize
        }
        let vSize: Int = string.count - 1 - intPos
        var values = [UInt8](repeating: 0x00, count: vSize)
        for i in 0..<vSize {
            let c = strBytes[i + intPos + 1]
            let decInt = decCharset[Int(c)]
            if decInt == -1 {
                throw .invalidCharacter
            }
            values[i] = UInt8(decInt)
        }
        let hrp = String(string[..<pos]).lowercased()
        guard let detectedVariant = verifyChecksum(hrp: hrp, values: values, variant: variant) else {
            throw .checksumMismatch
        }
        return Decoded(humanReadablePart: hrp, values: Array(values.prefix(vSize - 6)), variant: detectedVariant)
    }

    private static func createChecksum(hrp: String, values: Span<UInt8>, variant: Variant) -> [UInt8] {
        var enc = expandHRP(hrp)
        for v in values { enc.append(v) }
        enc.append(contentsOf: repeatElement(0x00, count: 6))
        let mod: UInt32 = polymod(enc.span) ^ variant.constant
        var ret = [UInt8](repeating: 0x00, count: 6)
        for i in 0..<6 {
            ret[i] = UInt8((mod >> (5 * (5 - i))) & 31)
        }
        return ret
    }

    /// The variant whose checksum `values` ends with, if it's `variant` or `variant` is `nil`.
    private static func verifyChecksum(hrp: String, values: [UInt8], variant: Variant?) -> Variant? {
        var data = expandHRP(hrp)
        data.append(contentsOf: values)
        let result = polymod(data.span)
        let detected: Variant
        switch result {
        case Variant.bech32.constant: detected = .bech32
        case Variant.bech32m.constant: detected = .bech32m
        default: return nil
        }
        if let variant, variant != detected { return nil }
        return detected
    }
}

/// Find the polynomial with value coefficients mod the generator as 30-bit.
private func polymod(_ values: Span<UInt8>) -> UInt32 {
    var chk: UInt32 = 1
    for v in values {
        let top = (chk >> 25)
        chk = (chk & 0x1ffffff) << 5 ^ UInt32(v)
        for i: UInt8 in 0..<5 {
            chk ^= ((top >> i) & 1) == 0 ? 0 : gen[Int(i)]
        }
    }
    return chk
}

/// Expand a HRP for use in checksum computation.
private func expandHRP(_ hrp: String) -> [UInt8] {
    let hrpBytes = Array(hrp.utf8)
    var result = [UInt8](repeating: 0x00, count: hrpBytes.count * 2 + 1)
    for (i, c) in hrpBytes.enumerated() {
        result[i] = c >> 5
        result[i + hrpBytes.count + 1] = c & 0x1f
    }
    result[hrpBytes.count] = 0
    return result
}
