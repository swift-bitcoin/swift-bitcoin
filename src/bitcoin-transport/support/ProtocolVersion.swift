import Foundation

package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

public enum ProtocolVersion: Int, Sendable, Comparable {
    case unsupported = 70015
    case latest = 70016
    case future = 70017

    init(_ value: Int) {
        self =
            if value == Self.latest.rawValue {
                .latest
            } else if value >= Self.future.rawValue {
                .future
            } else {
                .unsupported
            }
    }

    public static func < (lhs: ProtocolVersion, rhs: ProtocolVersion) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

extension ProtocolVersion: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let value: UInt32 = try .init(parsingLittleEndian: &input)
        self.init(Int(value))
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt32.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(UInt32(rawValue), as: UInt32.self, .littleEndian)
    }
}
