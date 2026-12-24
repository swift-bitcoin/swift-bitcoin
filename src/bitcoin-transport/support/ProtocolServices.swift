package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

/// The services a node offers its peers, as flags.
///
/// A node announces its services in ``VersionMessage/services``, and those of other nodes in ``NetworkAddress``.
/// Flags this type doesn't name are kept, so services a peer sends survive a round trip. For the full list, see
/// Bitcoin Core's [`protocol.h`][protocol].
///
/// [protocol]: https://github.com/bitcoin/bitcoin/blob/master/src/protocol.h
public struct ProtocolServices: OptionSet, Hashable, Sendable {
    /// Creates a set of services from its flags.
    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// The flags, as on the wire: a 64-bit field, of which this type keeps the bits that fit in an `Int`.
    public let rawValue: Int

    /// `NODE_NETWORK`: the node can serve the whole block chain.
    public static let network = Self(rawValue: 1 << 0)

    /// `NODE_BLOOM`: the node supports bloom-filtered connections ([BIP111]).
    ///
    /// [BIP111]: https://github.com/bitcoin/bips/blob/master/bip-0111.mediawiki
    public static let bloom = Self(rawValue: 1 << 2)

    /// `NODE_WITNESS`: the node can serve blocks and transactions with their witness data ([BIP144]).
    ///
    /// [BIP144]: https://github.com/bitcoin/bips/blob/master/bip-0144.mediawiki
    public static let witness = Self(rawValue: 1 << 3)

    /// `NODE_COMPACT_FILTERS`: the node can serve compact block filters ([BIP157]).
    ///
    /// [BIP157]: https://github.com/bitcoin/bips/blob/master/bip-0157.mediawiki
    public static let compactFilters = Self(rawValue: 1 << 6)

    /// `NODE_NETWORK_LIMITED`: the node can serve the last 288 blocks ([BIP159]).
    ///
    /// [BIP159]: https://github.com/bitcoin/bips/blob/master/bip-0159.mediawiki
    public static let networkLimited = Self(rawValue: 1 << 10)

    /// `NODE_P2P_V2`: the node supports the encrypted transport of [BIP324].
    ///
    /// [BIP324]: https://github.com/bitcoin/bips/blob/master/bip-0324.mediawiki
    public static let p2pV2 = Self(rawValue: 1 << 11)

    /// The services this implementation offers.
    package static let all: Self = [.network, .witness]
}

extension ProtocolServices: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        self.init(rawValue: Int(truncatingIfNeeded: try UInt64(parsingLittleEndian: &input)))
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt64.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(UInt64(truncatingIfNeeded: rawValue), as: UInt64.self, .littleEndian)
    }
}
