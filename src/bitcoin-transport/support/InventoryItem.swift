package import struct BinaryParsing.ParserSpan
public import enum BitcoinBase.DeserializationError
public import struct BitcoinBase.Hash256
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt

/// An object a node has or wants: a transaction or a block, by its hash.
///
/// Inventory items make up ``InventoryMessage``, ``GetDataMessage`` and ``NotFoundMessage``.
public struct InventoryItem: Hashable, Sendable {
    /// Creates an item for an object.
    public init(type: InventoryType, hash: Hash256) {
        self.type = type
        self.hash = hash
    }

    /// The kind of object, which says what ``hash`` is.
    public let type: InventoryType

    /// The object's hash: a transaction's ID or witness transaction ID, or a block's hash.
    ///
    /// As in the rest of the protocol, the hash is in its internal byte order: reversed from how it's displayed.
    public let hash: Hash256
}

extension InventoryItem: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        type = try InventoryType(parsing: &input)
        hash = try Hash256(parsing: &input)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(type)
        counter.countSize(Hash256.byteCount)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        try type.encode(into: &out)
        hash.encode(into: &out)
    }
}

/// The most items an `inv`, `getdata` or `notfound` message may hold: 50,000.
package let maxInventoryCount = 50_000

extension [InventoryItem] {
    package init(parsingInventory input: inout ParserSpan) throws {
        let count = try VarInt.count(parsing: &input)
        guard count <= maxInventoryCount else { throw DeserializationError.invalidData }
        self.init()
        reserveCapacity(count)
        for _ in 0..<count {
            append(try InventoryItem(parsing: &input))
        }
    }

    package func countInventoryBytes(into counter: inout BinarySizeCounter) {
        counter.count(VarInt(count))
        counter.countSize((MemoryLayout<UInt32>.size + Hash256.byteCount) * count)
    }

    package func encodeInventory(into out: inout OutputRawSpan) throws {
        try VarInt(count).encode(into: &out)
        for item in self {
            try item.encode(into: &out)
        }
    }
}
