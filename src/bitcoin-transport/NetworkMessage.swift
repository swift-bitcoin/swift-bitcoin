import BitcoinBlockchain
import Crypto

package import struct BinaryParsing.ParserSpan
public import enum BitcoinBase.DeserializationError
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.SHA256d // Internal

/// A message of the peer-to-peer protocol, as it travels between nodes: a header that says which network and command
/// it's for, and a payload.
///
/// Every message starts with a 24-byte header: the network's magic bytes, the command name padded with zeros to 12
/// bytes, the payload's size, and a checksum, the first 4 bytes of the payload's SHA256d hash. The payload follows.
///
/// To read messages from a stream of bytes, wait for ``headerSize`` bytes, get the payload's size from them with
/// ``payloadSize(inHeader:)``, wait for the rest, and create the message with ``init(_:)``:
///
/// ```swift
/// guard let payloadSize = NetworkMessage.payloadSize(inHeader: buffer.prefix(NetworkMessage.headerSize)),
///     payloadSize <= NetworkMessage.maxPayloadSize
/// else { … }
/// let message = try NetworkMessage(buffer.prefix(NetworkMessage.headerSize + payloadSize))
/// guard message.magicBytes == network.magicBytes, message.hasValidChecksum else { … }
/// ```
///
/// Send ``serialized``.
public struct NetworkMessage: Equatable, Sendable {
    /// Creates a message.
    ///
    /// - Parameters:
    ///   - command: The message's command.
    ///   - payload: The serialization of the payload that the command takes; empty for commands without one.
    ///   - magicBytes: The network's magic bytes, as ``NodeNetwork/magicBytes`` gives them.
    public init(_ command: MessageCommand, payload: [UInt8] = [], magicBytes: UInt32) {
        self.magicBytes = magicBytes
        self.command = command
        self.checksum = Self.checksum(payload)
        self.payload = payload
    }

    /// Creates a message that carries `payload`, with the payload's command.
    ///
    /// - Parameters:
    ///   - payload: The message's payload.
    ///   - magicBytes: The network's magic bytes, as ``NodeNetwork/magicBytes`` gives them.
    public init(_ payload: some MessagePayload, magicBytes: UInt32) {
        self.init(type(of: payload).command, payload: payload.serialized, magicBytes: magicBytes)
    }

    /// Creates a message from its serialization: its header and payload.
    ///
    /// The checksum isn't checked: see ``hasValidChecksum``.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one message and nothing more.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The message's serialization: its header and payload.
    public var serialized: [UInt8] { data }

    /// The magic bytes of the network the message is for, read as a little-endian integer.
    public let magicBytes: UInt32

    /// The message's command, which says what its payload is.
    public let command: MessageCommand

    /// The first 4 bytes of the payload's SHA256d hash, as a little-endian integer, as the header has them.
    package let checksum: UInt32

    /// The serialization of the message's payload; empty for commands without one.
    public let payload: [UInt8]

    /// Whether the header's checksum is the payload's.
    ///
    /// A message whose checksum doesn't match was corrupted, or forged; Bitcoin Core drops it.
    public var hasValidChecksum: Bool {
        checksum == Self.checksum(payload)
    }

    /// The payload, if the message's command is `P`'s.
    ///
    /// - Returns: `nil` when the message's ``command`` isn't ``MessagePayload/command``.
    /// - Throws: `DeserializationError` when the payload isn't a valid `P`.
    public func decodedPayload<P: MessagePayload>(as type: P.Type) throws(DeserializationError) -> P? {
        guard command == P.command else { return nil }
        return try P(payload)
    }

    /// The size of a message's header, in bytes.
    public static let headerSize = 24

    /// The largest payload a peer may send, in bytes.
    ///
    /// Matches Bitcoin Core's `MAX_PROTOCOL_MESSAGE_LENGTH`. Bitcoin Core disconnects a peer that announces a longer
    /// payload.
    public static let maxPayloadSize = 4_000_000

    /// The size of the payload that a message's header announces.
    ///
    /// - Parameter header: The message's first bytes, at least ``headerSize`` of them.
    /// - Returns: `nil` if `header` has fewer than ``headerSize`` bytes, or if the payload size doesn't fit `Int`
    ///   (only possible on 32-bit platforms).
    public static func payloadSize(inHeader header: some Collection<UInt8>) -> Int? {
        let bytes = Array(header.prefix(headerSize))
        guard bytes.count == headerSize else { return nil }
        let size = bytes[payloadSizeStartIndex..<payloadSizeEndIndex].reversed().reduce(UInt32(0)) {
            $0 << 8 | UInt32($1)
        }
        return Int(exactly: size)
    }

    package static let payloadSizeStartIndex = 16
    package static let payloadSizeEndIndex = 20

    private static func checksum(_ payload: [UInt8]) -> UInt32 {
        let hash = SHA256d.hash(bytes: payload.span.bytes)
        return unsafe hash.withUnsafeBytes { raw in
            UInt32(littleEndian: unsafe raw.loadUnaligned(as: UInt32.self))
        }
    }
}

extension NetworkMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        magicBytes = try UInt32(parsingLittleEndian: &input)
        command = try MessageCommand(parsing: &input)
        let payloadSize32 = try UInt32(parsingLittleEndian: &input)
        guard let payloadSize = Int(exactly: payloadSize32) else { throw DeserializationError.invalidData }
        checksum = try UInt32(parsingLittleEndian: &input)
        payload = try [UInt8](parsing: &input, byteCount: payloadSize)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt32.self)
        counter.count(command)
        counter.count(UInt32.self)
        counter.count(UInt32.self)
        counter.countSize(payload.count)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(magicBytes, as: UInt32.self, .littleEndian)
        try command.encode(into: &out)
        out.append(UInt32(payload.count), as: UInt32.self, .littleEndian)
        out.append(checksum, as: UInt32.self, .littleEndian)
        out.append(contentsOf: payload)
    }
}
