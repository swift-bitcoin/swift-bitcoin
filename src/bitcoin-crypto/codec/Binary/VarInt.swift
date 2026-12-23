package import struct BinaryParsing.ParserSpan

/// A Bitcoin protocol variable integer – sometimes referred to as compact integer.
///
/// The default behavior when working with `Array<BinaryCodable>` is to prefix all arrays with their count encoded a `VarInt`.
package struct VarInt: Equatable, Sendable {
    package init(_ value: Int) {
        rawValue = .init(value)
    }

    package init(rawValue: UInt64) {
        self.rawValue = rawValue
    }

    package private(set) var rawValue: UInt64

    /// The value as an `Int`, or `nil` if it's larger than `Int.max`.
    ///
    /// A compact size can be as large as `UInt64.max`, more than `Int` holds, and on 32-bit platforms anything above
    /// `UInt32.max` doesn't fit. To read a count from untrusted data, use `count(parsing:)`, which also checks it
    /// against what's left of the input.
    package var value: Int? { Int(exactly: rawValue) }
}

extension VarInt: BinaryCodable {
    /// Reads a compact size, which has to be in its shortest form, as Bitcoin Core requires.
    ///
    /// Throws ``BinaryDecodingError/nonCanonicalCompactSize`` for a value written in more bytes than it needs,
    /// such as `0xfd 0x05 0x00` for 5.
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let firstByte = try UInt8(parsing: &input)
        if firstByte < 0xfd {
            rawValue = UInt64(firstByte)
        } else if firstByte == 0xfd {
            let value = try UInt16(parsingLittleEndian: &input)
            guard value >= 0xfd else { throw BinaryDecodingError.nonCanonicalCompactSize }
            rawValue = UInt64(value)
        } else if firstByte == 0xfe {
            let value = try UInt32(parsingLittleEndian: &input)
            guard value > UInt16.max else { throw BinaryDecodingError.nonCanonicalCompactSize }
            rawValue = UInt64(value)
        } else {
            let value = try UInt64(parsingLittleEndian: &input)
            guard value > UInt32.max else { throw BinaryDecodingError.nonCanonicalCompactSize }
            rawValue = value
        }
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt8.self)
        switch rawValue {
        case 0xfd...UInt64(UInt16.max):
            counter.count(UInt16.self)
        case UInt64(UInt16.max) + 1...UInt64(UInt32.max):
            counter.count(UInt32.self)
        case UInt64(UInt32.max) + 1...UInt64.max:
            counter.count(UInt64.self)
        default: break
        }
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        if rawValue < 0xfd {
            out.append(UInt8(rawValue))
        } else if rawValue <= UInt16.max {
            out.append(UInt8(0xfd))
            out.append(UInt16(rawValue), as: UInt16.self, .littleEndian)
        } else if rawValue <= UInt32.max {
            out.append(UInt8(0xfe))
            out.append(UInt32(rawValue), as: UInt32.self, .littleEndian)
        } else {
            out.append(UInt8(0xff))
            out.append(rawValue, as: UInt64.self, .littleEndian)
        }
    }
}

extension VarInt {
    /// Reads a compact size that counts bytes, or elements of at least a byte, that follow it in `input`.
    ///
    /// The count comes from untrusted data, so it's checked before it is used: one larger than what is left of
    /// `input` is malformed, and taken on trust it could overflow `Int` (and trap) or make room for elements that
    /// aren't there.
    package static func count(parsing input: inout ParserSpan) throws(BinaryDecodingError) -> Int {
        guard let count = try? VarInt(parsing: &input) else { throw .outOfRange }
        guard count.rawValue <= UInt64(input.count) else { throw .outOfRange }
        return Int(count.rawValue)
    }
}
