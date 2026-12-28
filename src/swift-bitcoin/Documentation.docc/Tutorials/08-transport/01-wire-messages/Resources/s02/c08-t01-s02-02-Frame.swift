import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinTransport
import Foundation

struct Frame: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Frame a version handshake, a ping and its pong, and decode them back.")

    func run() throws {
        let magic = NodeNetwork.regtest.magicBytes

        // A version message with everything fixed, as one node would send another.
        let version = VersionMessage(
            services: [.network, .witness],
            timestamp: Date(timeIntervalSince1970: 1_767_225_600),
            nonce: 0x1122_3344_5566_7788,
            startHeight: 0)
        let versionMessage = NetworkMessage(version, magicBytes: magic)
        print("version:", versionMessage.command.rawValue)
        print("  serialized:", Base16.encode(versionMessage.serialized))
        print("  checksum valid:", versionMessage.hasValidChecksum)
        let decodedVersion = try versionMessage.decodedPayload(as: VersionMessage.self)
        print("  decoded protocol version:", decodedVersion?.protocolVersion.rawValue ?? "nil")
        print("  decoded nonce:", decodedVersion?.nonce ?? 0)
        print("  decoded user agent:", decodedVersion?.userAgent ?? "nil")

        // A ping with a fixed nonce, and the pong that answers it.
        let ping = PingMessage(nonce: 0x0011_2233_4455_6677)
        let pingMessage = NetworkMessage(ping, magicBytes: magic)
        print("ping:", pingMessage.command.rawValue)
        print("  serialized:", Base16.encode(pingMessage.serialized))

        let pong = PongMessage(answering: ping)
        let pongMessage = NetworkMessage(pong, magicBytes: magic)
        print("pong:", pongMessage.command.rawValue)
        print("  serialized:", Base16.encode(pongMessage.serialized))
        let decodedPong = try pongMessage.decodedPayload(as: PongMessage.self)
        print("  decoded nonce:", decodedPong?.nonce ?? 0)
    }
}
