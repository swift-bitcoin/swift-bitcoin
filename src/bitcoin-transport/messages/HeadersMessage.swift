package import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.Block
public import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt

/// A `headers` message: sends block headers.
///
/// A node sends headers in answer to a ``GetHeadersMessage``, and to announce new blocks to peers that sent
/// ``MessageCommand/sendheaders`` ([BIP130]). The headers are in chain order, each following the one before it. A
/// message with ``maxCount`` headers means there may be more: ask again from the last one.
///
/// Each header goes on the wire as a block with no transactions: 80 bytes and a transaction count of zero.
///
/// [BIP130]: https://github.com/bitcoin/bips/blob/master/bip-0130.mediawiki
public struct HeadersMessage: MessagePayload {
    /// Creates a message with the headers of some blocks.
    ///
    /// - Parameter headers: The blocks, in chain order. Their transactions, if any, are left out.
    ///
    /// - Precondition: There are at most ``maxCount`` headers.
    public init(headers: [Block]) {
        precondition(headers.count <= Self.maxCount)
        self.headers = headers.map(\.header)
    }

    /// ``MessageCommand/headers``.
    public static var command: MessageCommand { .headers }

    /// The most headers one message may hold: 2,000.
    public static let maxCount = 2_000

    /// The headers, as blocks without transactions.
    public let headers: [Block]

    /// Creates a message from its serialization.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more, with at most
    ///   ``maxCount`` headers, none of which has transactions.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization.
    public var serialized: [UInt8] { data }
}

extension HeadersMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let count = try VarInt.count(parsing: &input)
        guard count <= Self.maxCount else { throw DeserializationError.invalidData }
        var headers = [Block]()
        headers.reserveCapacity(count)
        for _ in 0..<count {
            let header = try Block(parsing: &input, format: .headerOnly)
            guard try VarInt(parsing: &input).rawValue == 0 else { throw DeserializationError.invalidData }
            headers.append(header)
        }
        self.headers = headers
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(VarInt(headers.count))
        counter.countSize(Block.minSize * headers.count)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        try VarInt(headers.count).encode(into: &out)
        for header in headers {
            try header.encode(into: &out, format: .headerOnly)
            try VarInt(0).encode(into: &out)
        }
    }
}
