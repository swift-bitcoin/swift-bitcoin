package import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.BlockHash
public import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt

/// A `getheaders` message: asks for the headers of the blocks after the ones the sender has.
///
/// The sender describes its chain with a locator: hashes of its blocks, from the tip back to the genesis block,
/// dense at first and sparser further back. The peer finds the first of them on its own best chain and answers with
/// a ``HeadersMessage`` holding the headers that follow it, up to ``stopHash`` or ``HeadersMessage/maxCount``
/// headers.
public struct GetHeadersMessage: MessagePayload {
    /// Creates a request for headers.
    ///
    /// - Parameters:
    ///   - protocolVersion: The sender's protocol version, as in its ``VersionMessage``.
    ///   - locator: Hashes of the sender's blocks, newest first.
    ///   - stopHash: The hash of the last header wanted, or `nil` for as many as fit in one message.
    ///
    /// - Precondition: There are at most ``maxLocatorCount`` hashes.
    public init(protocolVersion: ProtocolVersion = .latest, locator: [BlockHash], stopHash: BlockHash? = nil) {
        precondition(locator.count <= Self.maxLocatorCount)
        self.protocolVersion = protocolVersion
        self.locator = locator
        self.stopHash = stopHash
    }

    /// ``MessageCommand/getheaders``.
    public static var command: MessageCommand { .getheaders }

    /// The most locator hashes a message may hold: 101, as in Bitcoin Core.
    ///
    /// A locator needs about 10 hashes plus the base-2 logarithm of the chain's height, so more are never needed,
    /// and each costs the receiver a lookup.
    public static let maxLocatorCount = 101

    /// The sender's protocol version.
    public let protocolVersion: ProtocolVersion

    /// Hashes of the sender's blocks, newest first.
    public let locator: [BlockHash]

    /// The hash of the last header wanted, or `nil` for as many as fit in one message.
    ///
    /// Sent as 32 zero bytes when `nil`.
    public let stopHash: BlockHash?

    /// Creates a request from its serialization.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more, with at most
    ///   ``maxLocatorCount`` hashes.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization.
    public var serialized: [UInt8] { data }
}

extension GetHeadersMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        protocolVersion = try ProtocolVersion(parsing: &input)
        let count = try VarInt.count(parsing: &input)
        guard count <= Self.maxLocatorCount else { throw DeserializationError.invalidData }
        var locator = [BlockHash]()
        locator.reserveCapacity(count)
        for _ in 0..<count {
            locator.append(try BlockHash(parsing: &input))
        }
        self.locator = locator
        let stopHash = try BlockHash(parsing: &input)
        self.stopHash = stopHash == .zero ? nil : stopHash
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        protocolVersion.countBytes(into: &counter)
        counter.count(VarInt(locator.count))
        counter.countSize(hashLength * (locator.count + 1))
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        try protocolVersion.encode(into: &out)
        try VarInt(locator.count).encode(into: &out)
        for hash in locator {
            hash.encode(into: &out)
        }
        (stopHash ?? .zero).encode(into: &out)
    }
}

private let hashLength = 32
