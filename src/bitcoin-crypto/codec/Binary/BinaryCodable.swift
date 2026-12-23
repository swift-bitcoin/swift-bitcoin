package import struct BinaryParsing.ParserSpan

/// Encode and decode binary data with custom binary format.
///
/// Because the associated ``BinaryEncodable/BinaryFormat`` and ``BinaryDecodable/BinaryFormat`` share their identifier, these must be the same type.
///
/// If the Swift Language changes in the future to allow for different `BinaryFormat` types to be defined, this protocol can also be declared as `protocol BinaryCodable<BinaryFormat>: BinaryEncodable, BinaryDecodable {}`.
///
package typealias BinaryCodable = BinaryEncodable & BinaryDecodable

package protocol BinaryEncodable {
    associatedtype BinaryFormat

    func countBytes(into counter: inout BinarySizeCounter, format: BinaryFormat?)
    func encode(into out: inout OutputRawSpan, format: BinaryFormat?) throws
}

extension BinaryEncodable {
    package func countBytes(into counter: inout BinarySizeCounter) {
        countBytes(into: &counter, format: nil)
    }

    package func encode(into out: inout OutputRawSpan) throws {
        try encode(into: &out, format: nil)
    }

    package func binarySize(format: BinaryFormat?) -> Int {
        var counter = BinarySizeCounter()
        countBytes(into: &counter, format: format)
        return counter.size
    }

    package func data(binaryFormat: BinaryFormat?) -> [UInt8] {
        let maybeData = try? [UInt8](capacity: binarySize(format: binaryFormat)) { out in
            try encode(into: &out, format: binaryFormat)
        }
        return maybeData ?? []
    }

    /// The external binary representation's length in bytes.
    package var binarySize: Int {
        binarySize(format: nil)
    }

    /// The instance's external binary representation.
    package var data: [UInt8] {
        data(binaryFormat: nil)
    }
}

package protocol BinaryDecodable {
    associatedtype BinaryFormat

    init(parsing input: inout ParserSpan, format: BinaryFormat?) throws
}

extension BinaryDecodable {
    package init(parsing input: inout ParserSpan) throws {
        try self.init(parsing: &input, format: nil)
    }

    package init(_ data: [UInt8], binaryFormat: BinaryFormat?) throws {
        try self.init(data.span, binaryFormat: binaryFormat)
    }

    /// Creates a new instance from an external binary representation.
    package init(_ data: [UInt8]) throws {
        try self.init(data.span, binaryFormat: nil)
    }

    package init(_ data: Span<UInt8>, binaryFormat: BinaryFormat?) throws {
        var input = ParserSpan(data.bytes)
        try self.init(parsing: &input, format: binaryFormat)
    }

    package init(_ data: Span<UInt8>) throws {
        try self.init(data, binaryFormat: nil)
    }
}
