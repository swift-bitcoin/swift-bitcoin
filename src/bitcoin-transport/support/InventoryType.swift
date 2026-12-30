package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

/// The kind of object an ``InventoryItem`` names, which says what its hash is.
///
/// Types this implementation doesn't name are kept, so that a peer can announce them; nodes ignore items of types
/// they don't know.
public struct InventoryType: RawRepresentable, Hashable, Sendable {
    /// Creates a type from its number.
    ///
    /// - Precondition: `rawValue` fits in 32 bits, as it must on the wire.
    public init(rawValue: Int) {
        precondition(UInt32(exactly: rawValue) != nil || Int.bitWidth == 32, "An inventory type has 32 bits.")
        self.rawValue = rawValue
    }

    /// The type's number.
    public let rawValue: Int

    /// `MSG_TX`: a transaction, by its ID.
    public static let transaction = Self(rawValue: 1)

    /// `MSG_BLOCK`: a block, by its hash.
    public static let block = Self(rawValue: 2)

    /// `MSG_FILTERED_BLOCK`: a block, by its hash, to be sent as a `merkleblock` ([BIP37]). Only in `getdata`.
    ///
    /// [BIP37]: https://github.com/bitcoin/bips/blob/master/bip-0037.mediawiki
    public static let filteredBlock = Self(rawValue: 3)

    /// `MSG_CMPCT_BLOCK`: a block, by its hash, to be sent as a ``CompactBlockMessage`` ([BIP152]). Only in
    /// `getdata`.
    ///
    /// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
    public static let compactBlock = Self(rawValue: 4)

    /// `MSG_WTX`: a transaction, by its witness transaction ID ([BIP339]).
    ///
    /// [BIP339]: https://github.com/bitcoin/bips/blob/master/bip-0339.mediawiki
    public static let witnessTransaction = Self(rawValue: 5)

    /// `MSG_WITNESS_TX`: a transaction, by its ID, to be sent with its witness data ([BIP144]). Only in `getdata`.
    ///
    /// [BIP144]: https://github.com/bitcoin/bips/blob/master/bip-0144.mediawiki
    public static let legacyWitnessTransaction = Self(rawValue: 0x4000_0001)

    /// `MSG_WITNESS_BLOCK`: a block, by its hash, to be sent with its transactions' witness data ([BIP144]). Only in
    /// `getdata`.
    ///
    /// [BIP144]: https://github.com/bitcoin/bips/blob/master/bip-0144.mediawiki
    public static let witnessBlock = Self(rawValue: 0x4000_0002)

    /// `MSG_FILTERED_WITNESS_BLOCK`: a block, by its hash, to be sent as a `merkleblock` with witness data. Only in
    /// `getdata`.
    public static let filteredWitnessBlock = Self(rawValue: 0x4000_0003)
}

extension InventoryType: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        // On 32-bit platforms the wire value can exceed `Int.max`; keep its bit pattern so encoding round-trips.
        self.rawValue = Int(truncatingIfNeeded: try UInt32(parsingLittleEndian: &input))
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt32.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(UInt32(truncatingIfNeeded: rawValue), as: UInt32.self, .littleEndian)
    }
}
