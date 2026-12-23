import Crypto
import Foundation

package import struct BinaryParsing.ParserSpan
package import struct BinaryParsing.ParsingError // Internal
public import struct BitcoinBase.BlockHash
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter
public import struct BitcoinCrypto.VarInt // Internal

private let hashLength = SHA256.Digest.byteCount // 32 bytes

/// Return a `headers` packet containing the headers of blocks starting right after the last known hash in the block locator object, up to `hash_stop` or 2000 blocks, whichever comes first. To receive the next block headers, one needs to issue `getheaders` again with a new block locator object. Keep in mind that some clients may provide headers of blocks which are invalid if the block locator object contains a hash on the invalid branch.
public struct GetHeadersMessage: Equatable {
    public init(protocolVersion: ProtocolVersion, locatorHashes: [BlockHash], stopHash: BlockHash? = nil) {
        self.protocolVersion = protocolVersion
        self.locatorHashes = locatorHashes
        self.stopHash = stopHash ?? .zero
    }

    /// The protocol version number; the same as sent in the `version` message.
    let protocolVersion: ProtocolVersion

    /// block locator objects; newest back to genesis block (dense to start, but then sparse)
    public let locatorHashes: [BlockHash]

    /// The header hash of the last header hash being requested; set to all zeroes to request an `headers` message with all subsequent header hashes (a maximum of 2000 will be sent as a reply to this message; if you need more than 2000, you will need to send another `getheaders` message with a higher-height header hash as the first entry in block header hash field).
    public let stopHash: BlockHash
}

extension GetHeadersMessage: BinaryCodable {
    public enum ParseError: Error {
        /// There are more than ``GetHeadersMessage/maxLocatorCount`` locator hashes.
        case tooManyHashes
    }

    /// The most locator hashes a peer may send.
    ///
    /// Matches Bitcoin Core's `MAX_LOCATOR_SZ`. A locator needs about 10 plus log2 of the chain's height hashes, so
    /// more is never legitimate, and each one costs the node a lookup.
    public static let maxLocatorCount = 101

    package init(parsing input: inout ParserSpan, format: Never?) throws {
        protocolVersion = try ProtocolVersion(parsing: &input)

        // number of block locator hash entries
        let hashCount = try VarInt.count(parsing: &input)
        guard hashCount <= Self.maxLocatorCount else {
            throw ParsingError(userError: ParseError.tooManyHashes)
        }

        var locatorHashes = [BlockHash]()
        for _ in 0..<hashCount {
            let hash = try BlockHash(parsing: &input)
            locatorHashes.append(hash)
        }
        self.locatorHashes = locatorHashes

        stopHash = try BlockHash(parsing: &input)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        protocolVersion.countBytes(into: &counter)
        counter.count(VarInt(locatorHashes.count))
        counter.countSize(hashLength * locatorHashes.count)
        counter.countSize(hashLength)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        try protocolVersion.encode(into: &out)
        try VarInt(locatorHashes.count).encode(into: &out)
        for hash in locatorHashes {
            hash.encode(into: &out)
            // out.append(contentsOf: hash)
        }
        stopHash.encode(into: &out)
        // out.append(contentsOf: stopHash)
    }
}
