package import struct BinaryParsing.ParserSpan
public import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

/// An `inv` message: announces transactions or blocks that the sender has.
///
/// A node announces new transactions to its peers this way, and new blocks to peers that didn't ask for
/// `headers` announcements. A peer that wants an object answers with a ``GetDataMessage``.
public struct InventoryMessage: MessagePayload {
    /// Creates a message for some items.
    ///
    /// - Precondition: There are at most ``maxCount`` items.
    public init(items: [InventoryItem]) {
        precondition(items.count <= Self.maxCount)
        self.items = items
    }

    /// ``MessageCommand/inv``.
    public static var command: MessageCommand { .inv }

    /// The most items one message may hold: 50,000.
    public static let maxCount = maxInventoryCount

    /// The objects the message announces.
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

extension InventoryMessage: BinaryCodable {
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
