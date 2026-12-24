package import struct BinaryParsing.ParserSpan
import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt
public import struct Foundation.Date

/// The address of a node, as an ``AddrV2Message`` announces it ([BIP155]).
///
/// An address belongs to one of several networks: IPv4 and IPv6, or an overlay network such as Tor. Each network
/// gives its addresses a fixed length.
///
/// [BIP155]: https://github.com/bitcoin/bips/blob/master/bip-0155.mediawiki
public struct NetworkAddress: Hashable, Sendable {
    /// Creates a node's address.
    ///
    /// - Parameters:
    ///   - time: When the node was last seen. Sent as whole seconds since 1970.
    ///   - services: The services the node offers.
    ///   - network: The network of the address.
    ///   - address: The address, as the network encodes it.
    ///   - port: The node's port.
    ///
    /// Returns `nil` unless `address` has the network's ``Network/addressLength`` and `port` fits in 16 bits.
    public init?(
        time: Date, services: ProtocolServices, network: Network, address: some Collection<UInt8>, port: Int
    ) {
        guard address.count == network.addressLength, UInt16(exactly: port) != nil else { return nil }
        self.time = Date(timeIntervalSince1970: time.timeIntervalSince1970.rounded(.down))
        self.services = services
        self.network = network
        self.address = Array(address)
        self.port = port
    }

    /// Creates the address of a node on IPv4.
    public init(time: Date, services: ProtocolServices, address: IPv4Address, port: Int) {
        self.init(time: time, services: services, network: .ipv4, address: address.bytes, port: port)!
    }

    /// Creates the address of a node on IPv6.
    public init(time: Date, services: ProtocolServices, address: IPv6Address, port: Int) {
        self.init(time: time, services: services, network: .ipv6, address: address.bytes, port: port)!
    }

    /// When the node was last seen, to whole seconds.
    public let time: Date

    /// The services the node offers.
    public let services: ProtocolServices

    /// The network of the address.
    public let network: Network

    /// The address, as the network encodes it: ``Network/addressLength`` bytes.
    public let address: [UInt8]

    /// The node's port.
    public let port: Int

    /// The address, if it's on IPv4.
    public var ipv4Address: IPv4Address? {
        network == .ipv4 ? IPv4Address(address) : nil
    }

    /// The address, if it's on IPv6.
    public var ipv6Address: IPv6Address? {
        network == .ipv6 ? IPv6Address(address) : nil
    }
}

extension NetworkAddress {
    /// The network an address belongs to ([BIP155]).
    ///
    /// [BIP155]: https://github.com/bitcoin/bips/blob/master/bip-0155.mediawiki
    public enum Network: Int, Hashable, Sendable {
        /// IPv4, with 4-byte addresses.
        case ipv4 = 1

        /// IPv6, with 16-byte addresses.
        case ipv6 = 2

        /// Tor v2 onion services, with 10-byte addresses. Tor no longer supports them.
        case torV2 = 3

        /// Tor v3 onion services, with 32-byte addresses: the service's public key.
        case torV3 = 4

        /// I2P, with 32-byte addresses: the SHA-256 of the destination.
        case i2p = 5

        /// Cjdns, with 16-byte addresses.
        case cjdns = 6

        /// The length of the network's addresses, in bytes.
        public var addressLength: Int {
            switch self {
            case .ipv4: 4
            case .ipv6: 16
            case .torV2: 10
            case .torV3: 32
            case .i2p: 32
            case .cjdns: 16
            }
        }
    }
}

extension NetworkAddress: BinaryCodable {
    /// BIP155: clients should reject addresses longer than 512 bytes.
    private static let maxAddressLength = 512

    /// Reads an address, or `nil` for one on a network this type doesn't know, which BIP155 says to ignore.
    package static func parseIfKnown(_ input: inout ParserSpan) throws -> Self? {
        let time = Date(timeIntervalSince1970: Double(try UInt32(parsingLittleEndian: &input)))
        let services = ProtocolServices(rawValue: Int(truncatingIfNeeded: try VarInt(parsing: &input).rawValue))
        let networkID = Int(try UInt8(parsing: &input))
        let addressLength = try VarInt.count(parsing: &input)
        guard addressLength <= maxAddressLength else { throw DeserializationError.invalidData }
        let address = try [UInt8](parsing: &input, byteCount: addressLength)
        // Network byte order (BIP155).
        let port = Int(try UInt16(parsingBigEndian: &input))
        guard let network = Network(rawValue: networkID) else { return nil }
        // BIP155: clients must reject addresses of a known network with the wrong length.
        guard let value = Self(time: time, services: services, network: network, address: address, port: port) else {
            throw DeserializationError.invalidData
        }
        return value
    }

    package init(parsing input: inout ParserSpan, format: Never?) throws {
        guard let value = try Self.parseIfKnown(&input) else { throw DeserializationError.invalidData }
        self = value
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt32.self)
        counter.count(VarInt(rawValue: UInt64(truncatingIfNeeded: services.rawValue)))
        counter.count(UInt8.self)
        counter.count(VarInt(address.count))
        counter.countSize(address.count)
        counter.count(UInt16.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(UInt32(clamping: Int64(time.timeIntervalSince1970)), as: UInt32.self, .littleEndian)
        try VarInt(rawValue: UInt64(truncatingIfNeeded: services.rawValue)).encode(into: &out)
        out.append(UInt8(network.rawValue))
        try VarInt(address.count).encode(into: &out)
        out.append(contentsOf: address)
        out.append(UInt16(port), as: UInt16.self, .bigEndian)
    }
}
