import struct BinaryParsing.ParserSpan
import enum BitcoinCrypto.BinaryDecodingError
import struct BitcoinCrypto.VarInt

/// The transaction indexes of BIP152 messages, which are encoded as the difference from the previous index, minus one.
enum DifferentialIndex {
    /// The largest index: Bitcoin Core rejects indexes that overflow 16 bits.
    static let max = Int(UInt16.max)

    /// Reads the index after `previousIndex`, which is -1 for the first one.
    ///
    /// The difference comes from a peer, so it's checked before it's used: a compact size larger than `Int.max` would
    /// trap if converted, and a sum of many large differences would overflow.
    static func index(parsing input: inout ParserSpan, after previousIndex: Int) throws(BinaryDecodingError) -> Int {
        guard let difference = try? VarInt(parsing: &input), difference.rawValue <= UInt64(max) else {
            throw .outOfRange
        }
        let index = previousIndex + 1 + Int(difference.rawValue)
        guard index <= max else { throw .outOfRange }
        return index
    }

    /// Returns whether `indexes` can be encoded: ascending, without repeats, from 0 to ``max``.
    static func isValid(_ indexes: some Sequence<Int>) -> Bool {
        var previous = -1
        for index in indexes {
            guard index > previous, index <= max else { return false }
            previous = index
        }
        return true
    }

    /// Encodes `indexes` as their differences.
    static func differences(_ indexes: some Sequence<Int>) -> [VarInt] {
        var previous = -1
        return indexes.map { index in
            defer { previous = index }
            return VarInt(index - previous - 1)
        }
    }
}
