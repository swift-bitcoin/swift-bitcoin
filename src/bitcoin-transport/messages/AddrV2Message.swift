package import struct BinaryParsing.ParserSpan
public import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt

/// An `addrv2` message: announces the addresses of nodes, on any network ([BIP155]).
///
/// A node sends it, rather than the original `addr`, to peers that sent ``MessageCommand/sendaddrv2`` during the
/// handshake.
///
/// [BIP155]: https://github.com/bitcoin/bips/blob/master/bip-0155.mediawiki
public struct AddrV2Message: MessagePayload {
    /// Creates a message that announces addresses.
    ///
    /// - Precondition: There are at most ``maxCount`` addresses.
    public init(addresses: [NetworkAddress]) {
        precondition(addresses.count <= Self.maxCount)
        self.addresses = addresses
    }

    /// ``MessageCommand/addrv2``.
    public static var command: MessageCommand { .addrv2 }

    /// The most addresses one message may hold: 1,000.
    public static let maxCount = 1_000

    /// The addresses announced.
    ///
    /// When decoding, addresses on networks that ``NetworkAddress/Network`` doesn't know are left out, as BIP155
    /// says.
    public let addresses: [NetworkAddress]

    /// Creates a message from its serialization.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more, with at most
    ///   ``maxCount`` addresses, each of the right length for its network.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization.
    public var serialized: [UInt8] { data }
}

extension AddrV2Message: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let count = try VarInt.count(parsing: &input)
        guard count <= Self.maxCount else { throw DeserializationError.invalidData }
        var addresses = [NetworkAddress]()
        for _ in 0..<count {
            if let address = try NetworkAddress.parseIfKnown(&input) {
                addresses.append(address)
            }
        }
        self.addresses = addresses
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(VarInt(addresses.count))
        for address in addresses {
            counter.count(address)
        }
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        try VarInt(addresses.count).encode(into: &out)
        for address in addresses {
            try address.encode(into: &out)
        }
    }
}
