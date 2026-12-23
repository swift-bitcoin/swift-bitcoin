// Base16 (hex) encoding/decoding for byte sequences.
//
// Same API: `Base16Encoder.encode(_:)`, `Base16Decoder.decode(_:)` with the same error cases,
// `[UInt8](hex:)` and `.hex`. Same output for every valid input, and no unsafe code.

/// Encodes bytes into hexadecimal strings.
package struct Base16Encoder: Sendable {
    package init() {}

    package func encode(_ bytes: Span<UInt8>) -> String {
        var digits = [UInt8]()
        digits.reserveCapacity(bytes.count * 2)
        for byte in bytes {
            digits.append(hexDigit(byte >> 4))
            digits.append(hexDigit(byte & 0xF))
        }
        // Every element is an ASCII digit or lowercase letter, so nothing needs repairing.
        return String(decoding: digits, as: UTF8.self)
    }

    package func encode(_ bytes: some Sequence<UInt8>) -> String {
        var digits = [UInt8]()
        if let c = (bytes as? any Collection<UInt8>)?.count {
            digits.reserveCapacity(c * 2)
        }
        for byte in bytes {
            digits.append(hexDigit(byte >> 4))
            digits.append(hexDigit(byte & 0xF))
        }
        // Every element is an ASCII digit or lowercase letter, so nothing needs repairing.
        return String(decoding: digits, as: UTF8.self)
    }
}

/// Decodes raw data from hexadecimal strings.
package struct Base16Decoder: Sendable {
    package enum Error: Swift.Error, Sendable {
        case invalidHexValue, invalidString
    }

    package init() {}

    package func decode(_ hexString: String) throws(Error) -> [UInt8] {
        let utf8 = hexString.utf8
        guard utf8.count.isMultiple(of: 2) else {
            throw .invalidString
        }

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
private func nibble(_ digit: UInt8) throws(Base16Decoder.Error) -> UInt8 {
    switch digit {
    case UInt8(ascii: "0")...UInt8(ascii: "9"):
        digit - UInt8(ascii: "0")
    case UInt8(ascii: "a")...UInt8(ascii: "f"):
        digit - UInt8(ascii: "a") + 10
    case UInt8(ascii: "A")...UInt8(ascii: "F"):
        digit - UInt8(ascii: "A") + 10
    default:
        throw .invalidHexValue
    }
}

// MARK: - Convenience Extensions

extension Array where Element == UInt8 {
    /// Create instance from string containing hex digits.
    package init?(hex: String) {
        guard let decoded = try? Base16Decoder().decode(hex) else {
            return nil
        }
        self = decoded
    }
}

extension Sequence where Element == UInt8 {
    /// Hexadecimal (Base-16) string representation of bytes.
    package var hex: String { Base16Encoder().encode(self) }
}
