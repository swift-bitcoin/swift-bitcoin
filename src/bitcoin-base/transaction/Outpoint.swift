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
        guard let out32 = UInt32(exactly: out) else { return nil }
        self.init(unchecked: tx, out32: out32)
    }

    /// Creates a reference to an output of a previous transaction from its 32-bit index, which may exceed `Int` on
    /// 32-bit platforms such as WebAssembly (as ``coinbase`` does).
    public init(tx: TransactionIdentifier, out32: UInt32) {
        self.init(unchecked: tx, out32: out32)
    }

    /// Creates a reference to an output of a previous transaction without validating the index.
    ///
    /// Precondition: `out` fits the field's 32 bits, as it always does for a real output index.
    package init(unchecked tx: TransactionIdentifier, out: Int) {
        self.init(unchecked: tx, out32: UInt32(out))
    }

    package init(unchecked tx: TransactionIdentifier, out32: UInt32) {
        self.txID = tx
        self.rawValue32 = out32
    }

    /// The identifier of the transaction with the referenced output.
    public let txID: TransactionIdentifier

    /// The index of an output in the referenced transaction, as the wire format stores it.
    ///
    /// Stored in 32 bits whatever the platform's `Int`, so the coinbase null outpoint fits on 32-bit platforms too.
    @usableFromInline package let rawValue32: UInt32

    /// The index of an output in the referenced transaction.
    ///
    /// Traps on 32-bit platforms for the coinbase null outpoint, which is outside `Int`'s range there.
    public var out: Int { Int(rawValue32) }

    /// The outpoint meant for the single coinbase transaction input. Also known as _null_ outpoint or _null prevout_.
    public static let coinbase = Self(
        unchecked: TransactionIdentifier(Hash256(.init(repeating: 0))), // All zeroes
        out32: .max // or `0xffff_ffff`
    )
}

/// Binary codable extensions.
extension Outpoint: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let tx = try TransactionIdentifier(parsing: &input)
        let out32 = try UInt32(parsingLittleEndian: &input)
        self.init(unchecked: tx, out32: out32)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.countSize(Hash256.byteCount)
        counter.count(UInt32.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        txID.encode(into: &out)
        out.append(rawValue32, as: UInt32.self, .littleEndian)
    }
}
