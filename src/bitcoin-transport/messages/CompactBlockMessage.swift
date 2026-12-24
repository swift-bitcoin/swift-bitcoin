import BitcoinBlockchain

package import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.Block
public import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt

/// A `cmpctblock` message: sends a block as its header and short IDs of its transactions ([BIP152]).
///
/// Peers usually have most of a new block's transactions in their memory pools already, so a compact block names
/// them with 6-byte short IDs rather than sending them. It sends whole only the coinbase transaction and others the
/// receiver is unlikely to have, as ``prefilledTransactions``. The receiver asks for any it can't match with a
/// ``GetBlockTransactionsMessage``.
///
/// A short ID is the SipHash-2-4 of a transaction's witness transaction ID, keyed with the SHA-256 of the header and
/// ``nonce``, cut to its 6 low bytes.
///
/// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
public struct CompactBlockMessage: MessagePayload {
    /// Creates a compact block from its parts.
    ///
    /// - Parameters:
    ///   - header: The block's header. Its transactions, if any, are left out.
    ///   - nonce: The nonce that keys the short IDs.
    ///   - shortIDs: The short IDs of the transactions that aren't prefilled, in block order.
    ///   - prefilledTransactions: The transactions sent whole, in block order.
    ///
    /// - Precondition: The short IDs fit in 6 bytes, and the prefilled transactions' indices ascend, without repeats,
    ///   up to 65,535.
    public init(header: Block, nonce: UInt64, shortIDs: [UInt64], prefilledTransactions: [PrefilledTransaction]) {
        precondition(shortIDs.allSatisfy { $0 < 1 << 48 })
        precondition(DifferentialIndex.isValid(prefilledTransactions.map(\.index)))
        self.header = header.header
        self.nonce = nonce
        self.shortIDs = shortIDs
        self.prefilledTransactions = prefilledTransactions
    }

    /// Creates a compact block for a block.
    ///
    /// - Parameters:
    ///   - block: The block.
    ///   - nonce: The nonce that keys the short IDs; a random one by default.
    ///   - prefilledIndices: The positions of the transactions to send whole: the coinbase transaction's by default.
    ///
    /// - Precondition: `prefilledIndices` ascend, without repeats, and are positions of transactions in the block.
    public init(_ block: Block, nonce: UInt64 = .random(in: .min ... .max), prefilledIndices: [Int] = [0]) {
        precondition(prefilledIndices.allSatisfy(block.txs.indices.contains))
        self.init(
            header: block, nonce: nonce,
            shortIDs: block.shortTransactionIDs(nonce: nonce, dropIndices: prefilledIndices),
            prefilledTransactions: prefilledIndices.map { .init(index: $0, transaction: block.txs[$0]) })
    }

    /// ``MessageCommand/cmpctblock``.
    public static var command: MessageCommand { .cmpctblock }

    /// The block's header, as a block without transactions.
    public let header: Block

    /// The nonce that keys the short IDs.
    public let nonce: UInt64

    /// The short IDs of the transactions that aren't prefilled, in block order.
    ///
    /// Each is 6 bytes, so fits in the low 48 bits.
    public let shortIDs: [UInt64]

    /// The transactions sent whole, in block order: at least the coinbase transaction.
    public let prefilledTransactions: [PrefilledTransaction]

    /// Creates a compact block from its serialization.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more, with
    ///   prefilled transaction indices up to 65,535.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization.
    public var serialized: [UInt8] { data }
}

extension CompactBlockMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        header = try Block(parsing: &input, format: .headerOnly)
        nonce = try UInt64(parsingLittleEndian: &input)

        let shortIDCount = try VarInt.count(parsing: &input)
        var shortIDs = [UInt64]()
        for _ in 0..<shortIDCount {
            let low = try UInt32(parsingLittleEndian: &input)
            let high = try UInt16(parsingLittleEndian: &input)
            shortIDs.append(UInt64(high) << 32 | UInt64(low))
        }
        self.shortIDs = shortIDs

        let prefilledCount = try VarInt.count(parsing: &input)
        var prefilledTransactions = [PrefilledTransaction]()
        var previousIndex = -1
        for _ in 0..<prefilledCount {
            let transaction = try PrefilledTransaction(parsing: &input, format: .init(previousIndex: previousIndex))
            previousIndex = transaction.index
            prefilledTransactions.append(transaction)
        }
        self.prefilledTransactions = prefilledTransactions
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(header, format: .headerOnly)
        counter.count(UInt64.self)
        counter.count(VarInt(shortIDs.count))
        counter.countSize(6 * shortIDs.count)
        counter.count(VarInt(prefilledTransactions.count))
        var previousIndex = -1
        for transaction in prefilledTransactions {
            counter.count(transaction, format: .init(previousIndex: previousIndex))
            previousIndex = transaction.index
        }
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        try header.encode(into: &out, format: .headerOnly)
        out.append(nonce, as: UInt64.self, .littleEndian)

        try VarInt(shortIDs.count).encode(into: &out)
        for shortID in shortIDs {
            out.append(UInt32(truncatingIfNeeded: shortID), as: UInt32.self, .littleEndian)
            out.append(UInt16(truncatingIfNeeded: shortID >> 32), as: UInt16.self, .littleEndian)
        }

        try VarInt(prefilledTransactions.count).encode(into: &out)
        var previousIndex = -1
        for transaction in prefilledTransactions {
            try transaction.encode(into: &out, format: .init(previousIndex: previousIndex))
            previousIndex = transaction.index
        }
    }
}
