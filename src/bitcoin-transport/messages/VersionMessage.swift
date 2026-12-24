package import struct BinaryParsing.ParserSpan
public import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt
public import struct Foundation.Date

/// A `version` message: the first message each side of a connection sends.
///
/// It tells the peer the sender's protocol version, services and best height. The peer answers with
/// ``MessageCommand/verack``, and the connection is ready once both sides have sent and acknowledged theirs. Between
/// `version` and `verack`, a node may send ``MessageCommand/wtxidrelay`` and ``MessageCommand/sendaddrv2``.
///
/// For the fields, see the [protocol documentation][version].
///
/// [version]: https://en.bitcoin.it/wiki/Protocol_documentation#version
public struct VersionMessage: MessagePayload {
    /// Creates a version message.
    ///
    /// - Parameters:
    ///   - protocolVersion: The sender's protocol version.
    ///   - services: The services the sender offers.
    ///   - timestamp: The sender's time. Sent as whole seconds since 1970.
    ///   - receiverServices: The services the sender believes the receiver offers.
    ///   - receiverAddress: The receiver's address, as the sender sees it.
    ///   - receiverPort: The receiver's port, as the sender sees it.
    ///   - senderAddress: The sender's address, which nodes usually leave unspecified.
    ///   - senderPort: The sender's port, which nodes usually leave as zero.
    ///   - nonce: A random number, by which a node detects a connection to itself.
    ///   - userAgent: The sender's software, as in [BIP14]: `/SwiftBitcoin:0.1.0/`.
    ///   - startHeight: The height of the sender's best chain.
    ///   - relay: Whether the sender wants transactions announced to it ([BIP37]).
    ///
    /// - Precondition: The ports fit in 16 bits, `startHeight` fits in 32 bits, and `userAgent` has at most
    ///   ``maxUserAgentLength`` bytes in UTF-8.
    ///
    /// [BIP14]: https://github.com/bitcoin/bips/blob/master/bip-0014.mediawiki
    /// [BIP37]: https://github.com/bitcoin/bips/blob/master/bip-0037.mediawiki
    public init(
        protocolVersion: ProtocolVersion = .latest, services: ProtocolServices, timestamp: Date = .now,
        receiverServices: ProtocolServices = [], receiverAddress: IPv6Address = .any, receiverPort: Int = 0,
        senderAddress: IPv6Address = .any, senderPort: Int = 0, nonce: UInt64,
        userAgent: String = "/SwiftBitcoin:0.1.0/", startHeight: Int, relay: Bool = true
    ) {
        precondition(UInt16(exactly: receiverPort) != nil && UInt16(exactly: senderPort) != nil)
        precondition(Int32(exactly: startHeight) != nil)
        precondition(userAgent.utf8.count <= Self.maxUserAgentLength)
        self.protocolVersion = protocolVersion
        self.services = services
        self.timestamp = Date(timeIntervalSince1970: timestamp.timeIntervalSince1970.rounded(.down))
        self.receiverServices = receiverServices
        self.receiverAddress = receiverAddress
        self.receiverPort = receiverPort
        self.senderServices = services
        self.senderAddress = senderAddress
        self.senderPort = senderPort
        self.nonce = nonce
        self.userAgent = userAgent
        self.startHeight = startHeight
        self.relay = relay
    }

    /// ``MessageCommand/version``.
    public static var command: MessageCommand { .version }

    /// The longest user agent a message may hold, in bytes: 256, as in Bitcoin Core.
    public static let maxUserAgentLength = 256

    /// The sender's protocol version.
    public let protocolVersion: ProtocolVersion

    /// The services the sender offers.
    public let services: ProtocolServices

    /// The sender's time, to whole seconds.
    public let timestamp: Date

    /// The services the sender believes the receiver offers.
    public let receiverServices: ProtocolServices

    /// The receiver's address, as the sender sees it.
    public let receiverAddress: IPv6Address

    /// The receiver's port, as the sender sees it.
    public let receiverPort: Int

    /// The services the sender gives with its own address; the same as ``services``.
    public let senderServices: ProtocolServices

    /// The sender's address, which nodes usually leave unspecified.
    public let senderAddress: IPv6Address

    /// The sender's port.
    public let senderPort: Int

    /// A random number, by which a node detects a connection to itself.
    public let nonce: UInt64

    /// The sender's software, as in [BIP14]: `/Satoshi:28.0.0/`.
    ///
    /// [BIP14]: https://github.com/bitcoin/bips/blob/master/bip-0014.mediawiki
    public let userAgent: String

    /// The height of the sender's best chain.
    public let startHeight: Int

    /// Whether the sender wants transactions announced to it ([BIP37]).
    ///
    /// A message without the field, as older nodes send, reads as `true`.
    ///
    /// [BIP37]: https://github.com/bitcoin/bips/blob/master/bip-0037.mediawiki
    public let relay: Bool

    /// Creates a version message from its serialization.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more, with a user
    ///   agent of at most ``maxUserAgentLength`` bytes.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization.
    public var serialized: [UInt8] { data }
}

extension VersionMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        protocolVersion = try ProtocolVersion(parsing: &input)
        services = try ProtocolServices(parsing: &input)
        timestamp = Date(timeIntervalSince1970: Double(try Int64(parsingLittleEndian: &input)))
        receiverServices = try ProtocolServices(parsing: &input)
        receiverAddress = IPv6Address(try [UInt8](parsing: &input, byteCount: IPv6Address.byteCount))!
        receiverPort = Int(try UInt16(parsingBigEndian: &input))
        senderServices = try ProtocolServices(parsing: &input)
        senderAddress = IPv6Address(try [UInt8](parsing: &input, byteCount: IPv6Address.byteCount))!
        senderPort = Int(try UInt16(parsingBigEndian: &input))
        nonce = try UInt64(parsingLittleEndian: &input)
        let userAgentLength = try VarInt.count(parsing: &input)
        guard userAgentLength <= Self.maxUserAgentLength else { throw DeserializationError.invalidData }
        userAgent = String(decoding: try [UInt8](parsing: &input, byteCount: userAgentLength), as: UTF8.self)
        startHeight = Int(try Int32(parsingLittleEndian: &input))
        relay = input.isEmpty ? true : try UInt8(parsing: &input) != 0
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        protocolVersion.countBytes(into: &counter)
        counter.count(services)
        counter.count(Int64.self)
        counter.count(receiverServices)
        counter.countSize(IPv6Address.byteCount)
        counter.count(UInt16.self)
        counter.count(senderServices)
        counter.countSize(IPv6Address.byteCount)
        counter.count(UInt16.self)
        counter.count(UInt64.self)
        counter.count(VarInt(userAgent.utf8.count))
        counter.countSize(userAgent.utf8.count)
        counter.count(Int32.self)
        counter.count(UInt8.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        try protocolVersion.encode(into: &out)
        try services.encode(into: &out)
        out.append(Int64(timestamp.timeIntervalSince1970), as: Int64.self, .littleEndian)
        try receiverServices.encode(into: &out)
        out.append(contentsOf: receiverAddress.bytes)
        out.append(UInt16(receiverPort), as: UInt16.self, .bigEndian)
        try senderServices.encode(into: &out)
        out.append(contentsOf: senderAddress.bytes)
        out.append(UInt16(senderPort), as: UInt16.self, .bigEndian)
        out.append(nonce, as: UInt64.self, .littleEndian)
        try VarInt(userAgent.utf8.count).encode(into: &out)
        out.append(contentsOf: Array(userAgent.utf8))
        out.append(Int32(startHeight), as: Int32.self, .littleEndian)
        out.append(UInt8(relay ? 1 : 0))
    }
}
