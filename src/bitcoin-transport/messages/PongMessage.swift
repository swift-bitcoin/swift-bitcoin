package import struct BinaryParsing.ParserSpan
public import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

/// A `pong` message: answers a ``PingMessage`` ([BIP31]).
///
/// [BIP31]: https://github.com/bitcoin/bips/blob/master/bip-0031.mediawiki
public struct PongMessage: MessagePayload {
    /// Creates a pong with a ping's nonce.
    public init(nonce: UInt64) {
        self.nonce = nonce
    }

    /// Creates the pong that answers a ping.
    public init(answering ping: PingMessage) {
        self.init(nonce: ping.nonce)
    }

    /// ``MessageCommand/pong``.
    public static var command: MessageCommand { .pong }

    /// The nonce of the ping this pong answers.
    public let nonce: UInt64

    /// Creates a pong from its serialization: the 8-byte nonce.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization.
    public var serialized: [UInt8] { data }
}

extension PongMessage: BinaryCodable {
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
