package import struct BinaryParsing.ParserSpan
public import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

/// A `ping` message: checks that a connection is alive ([BIP31]).
///
/// The peer answers with a ``PongMessage`` holding the same nonce, which tells the sender the round-trip time.
///
/// [BIP31]: https://github.com/bitcoin/bips/blob/master/bip-0031.mediawiki
public struct PingMessage: MessagePayload {
    /// Creates a ping.
    ///
    /// - Parameter nonce: A number to match the pong with; a random one by default.
    public init(nonce: UInt64 = .random(in: .min ... .max)) {
        self.nonce = nonce
    }

    /// ``MessageCommand/ping``.
    public static var command: MessageCommand { .ping }

    /// The number the peer's pong repeats.
    public let nonce: UInt64

    /// Creates a ping from its serialization: the 8-byte nonce.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization.
    public var serialized: [UInt8] { data }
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
