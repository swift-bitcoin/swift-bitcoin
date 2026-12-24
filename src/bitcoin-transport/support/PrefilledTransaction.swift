package import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.Transaction
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt

/// A transaction that a ``CompactBlockMessage`` sends whole, with its position in the block ([BIP152]).
///
/// A compact block always sends its coinbase transaction this way, and may send others that the receiver is unlikely
/// to have.
///
/// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
public struct PrefilledTransaction: Equatable, Sendable {
    /// Creates a prefilled transaction.
    ///
    /// - Precondition: `index` isn't negative.
    public init(index: Int, transaction: Transaction) {
        precondition(index >= 0)
        self.index = index
        self.transaction = transaction
    }

    /// The transaction's position in the block.
    ///
    /// Sent as the difference from the previous prefilled transaction's index, minus one.
    public let index: Int

    /// The transaction, with its witness data.
    public let transaction: Transaction
}

extension PrefilledTransaction: BinaryCodable {
    package struct BinaryFormat {
        let previousIndex: Int
    }

    package init(parsing input: inout ParserSpan, format: BinaryFormat?) throws {
        index = try DifferentialIndex.index(parsing: &input, after: format?.previousIndex ?? -1)
        transaction = try Transaction(parsing: &input)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: BinaryFormat?) {
        counter.count(VarInt(index - (format?.previousIndex ?? -1) - 1))
        counter.count(transaction)
    }

    package func encode(into out: inout OutputRawSpan, format: BinaryFormat?) throws {
        try VarInt(index - (format?.previousIndex ?? -1) - 1).encode(into: &out)
        try transaction.encode(into: &out)
    }
}
