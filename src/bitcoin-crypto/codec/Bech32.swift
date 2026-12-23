public import protocol Foundation.LocalizedError // Internal

//import Crypto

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

public enum Bech32Variant: Sendable, CustomStringConvertible {
    case bech32, m

    public var description: String {
        switch self {
        case .bech32: "bech32"
        case .m: "bech32m"
        }
    }

    var constant: UInt32 {
        switch self {
        case .bech32: 1
        case .m: 0x2bc8_30a3
        }
    }
}

/// Encodes raw data into Bech32 and Bech32m strings used in BIP173 and BIP350 address formats.
public struct Bech32Encoder: Sendable {
    public init(_ variant: Bech32Variant) {
        self.variant = variant
    }

    public let variant: Bech32Variant

    /// An error that occurs when encoding.
    public enum Error: Swift.Error, Equatable, Sendable {
        /// A value that doesn't fit in 5 bits.
        case invalidValue(UInt8)
    }

    /// Encodes `values`, each of which must be below 32, after the human-readable part `hrp`.
    public func encode(_ hrp: String, values: Span<UInt8>) throws(Error) -> String {
        for value in values where value > 31 {
            throw .invalidValue(value)
        }
        let checksum = createChecksum(hrp: hrp, values: values)
        var ret = Array(hrp.utf8)
        ret.append(UInt8(ascii: "1"))
        ret.reserveCapacity(ret.count + values.count + checksum.count)
        for i in values { ret.append(encCharset[Int(i)]) }
        for i in checksum { ret.append(encCharset[Int(i)]) }
        return String(decoding: ret, as: UTF8.self)
    }

    public func encode(_ hrp: String, values: [UInt8]) throws(Error) -> String {
        try encode(hrp, values: values.span)
    }

    private func createChecksum(hrp: String, values: Span<UInt8>) -> [UInt8] {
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
}

/// Decodes raw data from Bech32 and Bech32m strings.
public struct Bech32Decoder: Sendable {
    public init(_ variant: Bech32Variant? = nil) {
        self.variant = variant
    }

    public let variant: Bech32Variant?

    /// Decode Bech32 string
    public func decode(_ str: String) throws(Error) -> (hrp: String, checksum: [UInt8], detectedVariant: Bech32Variant)
    {
        let strBytes = Array(str.utf8)
        guard strBytes.count <= 90 else {
            throw .stringLengthExceeded
        }
        var lower: Bool = false
        var upper: Bool = false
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
        guard let pos = str.lastIndex(of: checksumMarker) else {
            throw .noChecksumMarker
        }
        let intPos: Int = str.distance(from: str.startIndex, to: pos)
        guard intPos >= 1 else {
            throw .incorrectHrpSize
        }
        guard intPos + 7 <= str.count else {
            throw .incorrectChecksumSize
        }
        let vSize: Int = str.count - 1 - intPos
        var values = [UInt8](repeating: 0x00, count: vSize)
        for i in 0..<vSize {
            let c = strBytes[i + intPos + 1]
            let decInt = decCharset[Int(c)]
            if decInt == -1 {
                throw .invalidCharacter
            }
            values[i] = UInt8(decInt)
        }
        let hrp = String(str[..<pos]).lowercased()
        let verificationResult = verifyChecksum(hrp: hrp, checksum: values)
        guard verificationResult.checksumValid, let detectedVariant = verificationResult.detectedVariant else {
            throw .checksumMismatch
        }
        return (hrp, Array(values.prefix(vSize - 6)), detectedVariant)
    }

    private func verifyChecksum(
        hrp: String, checksum: [UInt8]
    ) -> (checksumValid: Bool, detectedVariant: Bech32Variant?) {
        var data = expandHRP(hrp)
        data.append(contentsOf: checksum)
        let result = polymod(data.span)
        guard result == Bech32Variant.bech32.constant || result == Bech32Variant.m.constant else {
            return (false, nil)
        }
        guard let variant else {
            // Decoder configuration does not specify a variant so we auto-detect.
            return (true, result == Bech32Variant.bech32.constant ? .bech32 : .m)
        }
        return (result == variant.constant, variant)
    }
}

/// Decodes raw data from Bech32 and Bech32m strings.
extension Bech32Decoder {
    public enum Error: LocalizedError {
        case nonUTF8String,
            nonPrintableCharacter,
            invalidCase,
            noChecksumMarker,
            incorrectHrpSize,
            incorrectChecksumSize,
            stringLengthExceeded,
            invalidCharacter,
            checksumMismatch

        public var errorDescription: String {
            switch self {
            case .checksumMismatch:
                "Checksum doesn't match"
            case .incorrectChecksumSize:
                "Checksum size too low"
            case .incorrectHrpSize:
                "Human-readable-part is too small or empty"
            case .invalidCase:
                "String contains mixed case characters"
            case .invalidCharacter:
                "Invalid character met on decoding"
            case .noChecksumMarker:
                "Checksum delimiter not found"
            case .nonPrintableCharacter:
                "Non printable character in input string"
            case .nonUTF8String:
                "String cannot be decoded by utf8 decoder"
            case .stringLengthExceeded:
                "Input string is too long"
            }
        }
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
