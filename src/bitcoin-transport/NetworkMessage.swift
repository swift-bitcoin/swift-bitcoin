import BitcoinBlockchain
import Crypto

package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.SHA256d // Internal

/// Any message sent or received by nodes on the peer-to-peer network.
public struct NetworkMessage: Equatable, Sendable {
    public init(_ command: MessageCommand, payload: [UInt8] = [], magicBytes: Int = NodeNetwork.regtest.magicBytes) {
        // TODO-017: Reconsider default regtest magic bytes

        self.magicBytes = magicBytes
        self.command = command
        let payloadHash = SHA256d.hash(bytes: payload.span.bytes)
        self.checksum = unsafe payloadHash.withUnsafeBytes { raw in
            UInt32(littleEndian: unsafe raw.loadUnaligned(as: UInt32.self))
        }
        self.payload = payload
    }

    /// Message start sequence (magic bytes) for the network.
    public let magicBytes: Int

    /// The message's command which also determines the type of payload – if any – that the message will carry.
    public let command: MessageCommand

    public let checksum: UInt32
    public let payload: [UInt8]

    public var isChecksumOk: Bool {
        let hash = SHA256d.hash(bytes: payload.span.bytes)
        let realChecksum = unsafe hash.withUnsafeBytes { raw in
            UInt32(littleEndian: unsafe raw.loadUnaligned(as: UInt32.self))
        }
        return checksum == realChecksum
    }

    /// The largest payload a peer may send, in bytes.
    ///
    /// Matches Bitcoin Core's `MAX_PROTOCOL_MESSAGE_LENGTH`. A peer that announces a longer payload is disconnected.
    public static let maxPayloadSize = 4_000_000

    public static let baseSize = 24
    public static let payloadSizeStartIndex = 16
    public static let payloadSizeEndIndex = 20
}

extension NetworkMessage: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        magicBytes = Int(try UInt32(parsingLittleEndian: &input))
        command = try MessageCommand(parsing: &input)
        let payloadSize = Int(try UInt32(parsingLittleEndian: &input))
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
        out.append(UInt32(magicBytes), as: UInt32.self, .littleEndian)
        try command.encode(into: &out)
        out.append(UInt32(payload.count), as: UInt32.self, .littleEndian)
        out.append(checksum, as: UInt32.self, .littleEndian)
        out.append(contentsOf: payload)
    }
}
