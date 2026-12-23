import Crypto
import Foundation

package import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.BlockHash
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt // Internal

/// BIP152: A `BlockTransactionsRequest` structure is used to list transaction indexes in a block being requested.
///
/// The `getblocktxn` message is defined as a message containing a serialized `BlockTransactionsRequest` message and `pchCommand == "getblocktxn"`.
///
public struct GetBlockTransactionsMessage: Equatable {
    public init(blockHash: BlockHash, txIndices: [Int]) {
        self.blockHash = blockHash
        self.txIndices = txIndices
    }

    /// The blockhash of the block which the transactions being requested are in.
    ///
    /// The output from a double-SHA256 of the block header, as used elsewhere. 32 bytes.
    ///
    public let blockHash: BlockHash

    /// The indexes of the transactions being requested in the block.
    ///
    /// List of CompactSizes. Differentially encoded.
    ///
    /// `indexes_length`: The number of transactions being requested. `CompactSize` (1 or 3 bytes). As used to encode array lengths elsewhere.
    ///
    public let txIndices: [Int]
}

extension GetBlockTransactionsMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        blockHash = try BlockHash(parsing: &input)
        let txCount = try VarInt.count(parsing: &input)

        var txIndices = [Int]()
        var previousIndex = -1
        for _ in 0..<txCount {
            let index = try DifferentialIndex.index(parsing: &input, after: previousIndex)
            txIndices.append(index)
            previousIndex = index
        }
        self.txIndices = txIndices
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.countSize(hashLength)
        counter.count(VarInt(txIndices.count))
        var previousIndex = Int?.none
        for index in txIndices {
            let indexDiff =
                if let previousIndex {
                    index - previousIndex - 1
                } else {
                    index
                }
            previousIndex = index
            counter.count(VarInt(indexDiff))
        }
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        blockHash.encode(into: &out)
        try VarInt(txIndices.count).encode(into: &out)
        var previousIndex = Int?.none
        for index in txIndices {
            let indexDiff =
                if let previousIndex {
                    index - previousIndex - 1
                } else {
                    index
                }
            previousIndex = index
            try VarInt(indexDiff).encode(into: &out)
        }
    }
}

private let hashLength = SHA256.Digest.byteCount // 32 bytes
