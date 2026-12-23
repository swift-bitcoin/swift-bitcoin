import Foundation

package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

/// A reference to a specific ``TransactionOutput`` of a particular ``Transaction`` which is stored in a ``Transaction/Input``.
public struct Outpoint: Equatable, Hashable, Sendable {
    /// Creates a reference to an output of a previous transaction.
    /// - Parameters:
    ///   - tx: The identifier for the previous transaction being referenced.
    ///   - out: The index within the previous transaction corresponding to the desired output.
    /// - Returns: `nil` unless `out` fits the field's 32 bits: `0...UInt32.max`.
    public init?(tx: TransactionIdentifier, out: Int) {
        guard (0...Int(UInt32.max)).contains(out) else { return nil }
        self.init(unchecked: tx, out: out)
    }

    package init(unchecked tx: TransactionIdentifier, out: Int) {
        self.txID = tx
        self.out = out
    }

    // The identifier for the transaction containing the referenced output.
    public let txID: TransactionIdentifier

    /// The index of an output in the referenced transaction.
    public let out: Int

    /// The outpoint meant for the single coinbase transaction input. Also known as _null_ outpoint or _null prevout_.
    public static let coinbase = Self(
        unchecked: TransactionIdentifier(Hash256(.init(repeating: 0))), // All zeroes
        out: 0xffff_ffff // or `UInt32.max`
    )
}

/// Binary codable extensions.
extension Outpoint: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let tx = try TransactionIdentifier(parsing: &input)
        let out = Int(try UInt32(parsingLittleEndian: &input))
        self.init(unchecked: tx, out: out)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.countSize(Hash256.byteCount)
        counter.count(UInt32.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        txID.encode(into: &out)
        out.append(UInt32(self.out), as: UInt32.self, .littleEndian)
    }
}
