import Foundation

package import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.BlockHash
public import struct BitcoinBase.Hash256 // Internal
public import struct BitcoinBase.Transaction
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt // Internal

/// BIP152: A `BlockTransactions` structure is used to provide some of the transactions in a block, as requested.
///
/// The `blocktxn` message is defined as a message containing a serialized `BlockTransactions` message and `pchCommand == "blocktxn"`.
///
public struct BlockTransactionsMessage: Equatable {
    public init(blockHash: BlockHash, txs: [Transaction]) {
        self.blockHash = blockHash
        self.txs = txs
    }

    /// The blockhash of the block which the transactions being provided are in.
    ///
    /// The output from a double-SHA256 of the block header, as used elsewhere. 32 bytes.
    ///
    public let blockHash: BlockHash

    /// The transactions provided.
    ///
    /// As encoded in "tx" messages in response to getdata `MSG_TX`.
    ///
    /// `transactions_length`: The number of transactions provided. CompactSize.
    ///
    public let txs: [Transaction]
}

extension BlockTransactionsMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        blockHash = try BlockHash(parsing: &input)
        let txCount = try VarInt.count(parsing: &input)
        var txs = [Transaction]()
        for _ in 0..<txCount {
            let tx = try Transaction(parsing: &input)
            txs.append(tx)
        }
        self.txs = txs
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.countSize(Hash256.byteCount)
        counter.count(VarInt(txs.count))
        for tx in txs {
            tx.countBytes(into: &counter)
        }
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        blockHash.encode(into: &out)
        try VarInt(txs.count).encode(into: &out)
        for tx in txs {
            try tx.encode(into: &out)
        }
    }
}
