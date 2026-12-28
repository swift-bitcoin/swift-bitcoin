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
    }
}
