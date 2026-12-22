import Foundation

public import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.Amount
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter

/// BIP133 - https://github.com/bitcoin/bips/blob/master/bip-0133.mediawiki
public struct FeeFilterMessage: Equatable {
    /// Satoshis per virtual byte.
    public let feeRate: Amount
}

extension FeeFilterMessage: BinaryCodable {
    public init(parsing input: inout ParserSpan, format: Never?) throws {
        // A signed 64-bit amount, as in Bitcoin Core (`CAmount`). Read as unsigned and converted, a value above
        // `Int64.max` would trap.
        feeRate = Amount(rawValue: try Int64(parsingLittleEndian: &input))
    }

    public func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(Int64.self)
    }

    public func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(feeRate.rawValue, as: Int64.self, .littleEndian)
    }
}
