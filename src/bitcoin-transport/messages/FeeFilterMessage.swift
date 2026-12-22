import Foundation

public import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.Amount
public import struct BitcoinBase.FeeRate
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter

/// BIP133 - https://github.com/bitcoin/bips/blob/master/bip-0133.mediawiki
public struct FeeFilterMessage: Equatable {
    /// The lowest fee rate of transactions the sender wants announced to it.
    ///
    /// Sent as satoshis per 1,000 virtual bytes (BIP133).
    public let feeRate: FeeRate
}

extension FeeFilterMessage: BinaryCodable {
    public init(parsing input: inout ParserSpan, format: Never?) throws {
        // A signed 64-bit amount, as in Bitcoin Core (`CAmount`). Read as unsigned and converted, a value above
        // `Int64.max` would trap.
        feeRate = FeeRate(satoshisPerKilovirtualByte: Amount(rawValue: try Int64(parsingLittleEndian: &input)))
    }

    public func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(Int64.self)
    }

    public func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(feeRate.satoshisPerKilovirtualByte.rawValue, as: Int64.self, .littleEndian)
    }
}
