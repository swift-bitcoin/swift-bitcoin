package import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.BlockHash
public import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt

/// A `getblocktxn` message: asks for transactions of a block that the sender couldn't fill in from a compact block
/// ([BIP152]).
///
/// After it receives a ``CompactBlockMessage``, a node matches the short IDs against the transactions it has, and
/// asks for the rest by their positions in the block. The peer answers with a ``BlockTransactionsMessage``.
///
/// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
public struct GetBlockTransactionsMessage: MessagePayload {
    /// Creates a request for transactions of a block.
    ///
    /// - Parameters:
    ///   - blockHash: The block's hash.
    ///   - indices: The positions of the transactions in the block.
    ///
    /// - Precondition: `indices` ascend, without repeats, from 0 to 65,535.
    public init(blockHash: BlockHash, indices: [Int]) {
        precondition(DifferentialIndex.isValid(indices))
        self.blockHash = blockHash
        self.indices = indices
    }

    /// ``MessageCommand/getblocktxn``.
    public static var command: MessageCommand { .getblocktxn }

    /// The block's hash.
    public let blockHash: BlockHash

    /// The positions of the transactions in the block, in ascending order.
    ///
    /// Each is sent as the difference from the previous one, minus one.
    public let indices: [Int]

    /// Creates a request from its serialization.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more, with indices
    ///   up to 65,535.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization.
    public var serialized: [UInt8] { data }
}

extension GetBlockTransactionsMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        blockHash = try BlockHash(parsing: &input)
        let count = try VarInt.count(parsing: &input)
        var indices = [Int]()
        var previousIndex = -1
        for _ in 0..<count {
            let index = try DifferentialIndex.index(parsing: &input, after: previousIndex)
            indices.append(index)
            previousIndex = index
        }
        self.indices = indices
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.countSize(32)
        counter.count(VarInt(indices.count))
        for difference in DifferentialIndex.differences(indices) {
            counter.count(difference)
        }
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        blockHash.encode(into: &out)
        try VarInt(indices.count).encode(into: &out)
        for difference in DifferentialIndex.differences(indices) {
            try difference.encode(into: &out)
        }
    }
}
