package import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.Amount
public import enum BitcoinBase.DeserializationError
public import struct BitcoinBase.FeeRate
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

/// A `feefilter` message: asks the peer not to announce transactions below a fee rate ([BIP133]).
///
/// A node sends it after the handshake, and again when its minimum changes. ``NodeService`` sends its blockchain's
/// `BlockchainService.Config.minRelayFeeRate`.
///
/// [BIP133]: https://github.com/bitcoin/bips/blob/master/bip-0133.mediawiki
public struct FeeFilterMessage: MessagePayload {
    /// Creates a message that asks for transactions at or above a fee rate.
    public init(feeRate: FeeRate) {
        self.feeRate = feeRate
    }

    /// ``MessageCommand/feefilter``.
    public static var command: MessageCommand { .feefilter }

    /// The lowest fee rate of transactions the sender wants announced to it.
    ///
    /// Sent as satoshis per 1,000 virtual bytes.
    public let feeRate: FeeRate

    /// Creates a message from its serialization: the fee rate, as 8 bytes.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization.
    public var serialized: [UInt8] { data }
}

extension FeeFilterMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        // A signed 64-bit amount, as in Bitcoin Core (`CAmount`). Read as unsigned and converted, a value above
        // `Int64.max` would trap.
        feeRate = FeeRate(satoshisPerKilovirtualByte: Amount(rawValue: try Int64(parsingLittleEndian: &input)))
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(Int64.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(feeRate.satoshisPerKilovirtualByte.rawValue, as: Int64.self, .littleEndian)
    }
}
