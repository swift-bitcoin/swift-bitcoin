package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

/// The version of the peer-to-peer protocol that a node speaks, which says which messages and fields it knows.
///
/// A node sends its version in ``VersionMessage/protocolVersion``, and again in each ``GetHeadersMessage``. Versions
/// only grow, so they compare as numbers. For what each one added, see Bitcoin Core's [`version.h`][version].
///
/// [version]: https://github.com/bitcoin/bitcoin/blob/master/src/node/protocol_version.h
public struct ProtocolVersion: RawRepresentable, Hashable, Comparable, Sendable, CustomStringConvertible {
    /// Creates a protocol version from its number.
    ///
    /// - Precondition: `rawValue` fits in 32 bits, as it must on the wire.
    public init(rawValue: Int) {
        precondition(Int32(exactly: rawValue) != nil, "A protocol version has 32 bits.")
        self.rawValue = rawValue
    }

    /// The version's number, such as 70016.
    public let rawValue: Int

    /// The version's number.
    public var description: String { rawValue.description }

    /// 70016, the version that added `wtxidrelay` ([BIP339]): the latest this implementation speaks.
    ///
    /// [BIP339]: https://github.com/bitcoin/bips/blob/master/bip-0339.mediawiki
    public static let latest = Self(rawValue: 70016)

    /// Returns whether the first version is older than the second.
    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

extension ProtocolVersion: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        // Signed, as Bitcoin Core reads it.
        self.init(rawValue: Int(try Int32(parsingLittleEndian: &input)))
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(Int32.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(Int32(rawValue), as: Int32.self, .littleEndian)
    }
}
