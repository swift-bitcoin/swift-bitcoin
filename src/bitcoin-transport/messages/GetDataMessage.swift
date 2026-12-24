package import struct BinaryParsing.ParserSpan
public import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

/// A `getdata` message: asks for transactions or blocks.
///
/// A node usually asks for objects a peer announced in an ``InventoryMessage``. The peer answers with a `tx`,
/// `block`, ``CompactBlockMessage`` or `merkleblock` message for each item it has, as the item's
/// ``InventoryItem/type`` says, and a ``NotFoundMessage`` for the rest. Transactions are only available while
/// they're in the peer's memory pool.
public struct GetDataMessage: MessagePayload {
    /// Creates a message for some items.
    ///
    /// - Precondition: There are at most ``maxCount`` items.
    public init(items: [InventoryItem]) {
        precondition(items.count <= Self.maxCount)
        self.items = items
    }

    /// ``MessageCommand/getdata``.
    public static var command: MessageCommand { .getdata }

    /// The most items one message may hold: 50,000.
    public static let maxCount = maxInventoryCount

    /// The objects the message asks for.
    public let items: [InventoryItem]

    /// Creates a message from its serialization.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more, with at most
    ///   ``maxCount`` items.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization.
    public var serialized: [UInt8] { data }
}

extension GetDataMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        items = try [InventoryItem](parsingInventory: &input)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        items.countInventoryBytes(into: &counter)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        try items.encodeInventory(into: &out)
    }
}
