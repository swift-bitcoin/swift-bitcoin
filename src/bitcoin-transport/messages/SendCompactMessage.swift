package import struct BinaryParsing.ParserSpan
public import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

/// A `sendcmpct` message: says whether, and how, the sender wants new blocks announced as compact blocks
/// ([BIP152]).
///
/// In low-bandwidth mode, a peer announces a block with `inv` or `headers` and sends a ``CompactBlockMessage`` when
/// asked for one. In high-bandwidth mode, it sends the ``CompactBlockMessage`` right away, before it has validated
/// the whole block.
///
/// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
public struct SendCompactMessage: MessagePayload {
    /// Creates a message that asks for compact blocks.
    ///
    /// - Parameters:
    ///   - highBandwidth: Whether the peer should send compact blocks without being asked.
    ///   - version: The version of compact blocks: 2, the one with witness transaction IDs, by default.
    ///
    /// - Precondition: `version` isn't negative.
    public init(highBandwidth: Bool = false, version: Int = 2) {
        precondition(version >= 0)
        self.highBandwidth = highBandwidth
        self.version = version
    }

    /// ``MessageCommand/sendcmpct``.
    public static var command: MessageCommand { .sendcmpct }

    /// Whether the peer should send compact blocks without being asked.
    public let highBandwidth: Bool

    /// The version of compact blocks: 1 uses transaction IDs, 2 witness transaction IDs.
    ///
    /// Sent as 8 bytes; a larger value than an `Int` holds is read as `Int.max`.
    public let version: Int

    /// Creates a message from its serialization: a 1-byte flag and an 8-byte version.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization.
    public var serialized: [UInt8] { data }
}

extension SendCompactMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        highBandwidth = try UInt8(parsing: &input) != 0
        version = Int(clamping: try UInt64(parsingLittleEndian: &input))
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt8.self)
        counter.count(UInt64.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(highBandwidth ? 1 : 0, as: UInt8.self)
        out.append(UInt64(version), as: UInt64.self, .littleEndian)
    }
}
