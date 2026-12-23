import Foundation

package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

public struct PingMessage: Equatable, Sendable {
    init() {
        self.nonce = .random(in: UInt64.min...UInt64.max)
    }

    public let nonce: UInt64
}

extension PingMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        nonce = try .init(parsingLittleEndian: &input)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt64.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(nonce, as: UInt64.self, .littleEndian)
    }
}
