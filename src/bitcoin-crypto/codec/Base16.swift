/// The hexadecimal encoding of bytes: two digits per byte, most significant first.
///
/// Encoding writes lowercase digits; decoding accepts either case.
///
/// ```swift
/// let string = Base16.encode([0xde, 0xad, 0xbe, 0xef])  // "deadbeef"
/// let bytes = try Base16.decode("DEADBEEF")            // [0xde, 0xad, 0xbe, 0xef]
/// ```
///
/// Hashes, transaction identifiers and other 256-bit values have their own `displayHex`, because Bitcoin shows them
/// with their bytes reversed.
public enum Base16 {
    /// An error that occurs when decoding a hexadecimal string.
    public enum Error: Swift.Error, Equatable, Sendable, CustomStringConvertible {
        /// The string has an odd number of digits, so it doesn't spell whole bytes.
        case oddLength
        /// The string has a character other than `0`–`9`, `a`–`f` and `A`–`F`.
        case invalidCharacter

        /// A short explanation of the error.
        public var description: String {
            switch self {
            case .oddLength: "The hexadecimal string has an odd number of digits"
            case .invalidCharacter: "The string has a character that isn't a hexadecimal digit"
            }
        }
    }

    /// Encodes bytes as lowercase hexadecimal digits.
    public static func encode(_ bytes: some Sequence<UInt8>) -> String {
        var digits = [UInt8]()
        digits.reserveCapacity(bytes.underestimatedCount * 2)
        for byte in bytes {
            digits.append(hexDigit(byte >> 4))
            digits.append(hexDigit(byte & 0xF))
        }
        // Every element is an ASCII digit or lowercase letter, so nothing needs repairing.
        return String(decoding: digits, as: UTF8.self)
    }

    /// Encodes a fixed number of bytes, such as a hash's, as lowercase hexadecimal digits.
    public static func encode<let count: Int>(_ bytes: InlineArray<count, UInt8>) -> String {
        encode(bytes.span)
    }

    /// Encodes bytes as lowercase hexadecimal digits.
    package static func encode(_ bytes: Span<UInt8>) -> String {
        var digits = [UInt8]()
        digits.reserveCapacity(bytes.count * 2)
        for index in bytes.indices {
            digits.append(hexDigit(bytes[index] >> 4))
            digits.append(hexDigit(bytes[index] & 0xF))
        }
        return String(decoding: digits, as: UTF8.self)
    }

    /// Decodes hexadecimal digits, in either case, into bytes.
    ///
    /// - Throws: ``Error`` unless the string is an even number of hexadecimal digits, with nothing else.
    public static func decode(_ string: some StringProtocol) throws(Error) -> [UInt8] {
        let utf8 = string.utf8
        guard utf8.count.isMultiple(of: 2) else { throw .oddLength }
        var bytes = [UInt8]()
        bytes.reserveCapacity(utf8.count / 2)
        var digits = utf8.makeIterator()
        while let high = digits.next(), let low = digits.next() {
            bytes.append(try nibble(high) << 4 | nibble(low))
        }
        return bytes
    }
}

/// The lowercase ASCII hex digit for `value`, which must be 0 through 15.
private func hexDigit(_ value: UInt8) -> UInt8 {
    value < 10 ? UInt8(ascii: "0") + value : UInt8(ascii: "a") + value - 10
}

/// The value of an ASCII hex digit, in either case.
private func nibble(_ digit: UInt8) throws(Base16.Error) -> UInt8 {
    switch digit {
    case UInt8(ascii: "0")...UInt8(ascii: "9"): digit - UInt8(ascii: "0")
    case UInt8(ascii: "a")...UInt8(ascii: "f"): digit - UInt8(ascii: "a") + 10
    case UInt8(ascii: "A")...UInt8(ascii: "F"): digit - UInt8(ascii: "A") + 10
    default: throw .invalidCharacter
    }
}

// MARK: - Package conveniences

extension Array where Element == UInt8 {
    /// Creates bytes from hexadecimal digits, or `nil` if they aren't valid. See ``Base16/decode(_:)``.
    package init?(hex: String) {
        guard let bytes = try? Base16.decode(hex) else { return nil }
        self = bytes
    }
}

extension Sequence where Element == UInt8 {
    /// The bytes as lowercase hexadecimal digits. See ``Base16/encode(_:)-(Sequence<UInt8>)``.
    package var hex: String { Base16.encode(self) }
}
