package import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.BlockHash
public import enum BitcoinBase.DeserializationError
public import struct BitcoinBase.Transaction
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt

/// A `blocktxn` message: sends transactions of a block, in answer to a ``GetBlockTransactionsMessage`` ([BIP152]).
///
/// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
public struct BlockTransactionsMessage: MessagePayload {
    /// Creates a message with transactions of a block.
    ///
    /// - Parameters:
    ///   - blockHash: The block's hash.
    ///   - transactions: The transactions requested, in the order of the request's indices.
    public init(blockHash: BlockHash, transactions: [Transaction]) {
        self.blockHash = blockHash
        self.transactions = transactions
    }

    /// ``MessageCommand/blocktxn``.
    public static var command: MessageCommand { .blocktxn }

    /// The block's hash.
    public let blockHash: BlockHash

    /// The transactions requested, in the order of the request's indices, with their witness data.
    public let transactions: [Transaction]

    /// Creates a message from its serialization.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization.
    public var serialized: [UInt8] { data }
}

extension BlockTransactionsMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        blockHash = try BlockHash(parsing: &input)
        let count = try VarInt.count(parsing: &input)
        var transactions = [Transaction]()
        for _ in 0..<count {
            transactions.append(try Transaction(parsing: &input))
        }
        self.transactions = transactions
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.countSize(32)
        counter.count(VarInt(transactions.count))
        for transaction in transactions {
            counter.count(transaction)
        }
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        blockHash.encode(into: &out)
        try VarInt(transactions.count).encode(into: &out)
        for transaction in transactions {
            try transaction.encode(into: &out)
        }
    }
}
