import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinTransport
import Foundation

struct Headers: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Frame the Bitcoin mainnet genesis block header into a headers message.")

    func run() throws {
        let magic = NodeNetwork.mainnet.magicBytes

        // The famous genesis block header, field by field.
        guard let merkleRoot = Hash256(try Base16.decode("4a5e1e4baab89f3a32518a88c31bc87f618f76673e2cc77ab2127b7afdeda33b").reversed()) else {
            throw ValidationError("Invalid hash.")
        }
        guard let genesis = Block(
            version: 1,
            previous: BlockHash(Hash256.zero),
            merkleRoot: MerkleRoot(merkleRoot),
            time: Date(timeIntervalSince1970: 1_231_006_505),
            compactTarget: 0x1d00_ffff,
            nonce: 2_083_236_893) else {
            throw ValidationError("The genesis header fields don't fit their encodings.")
        }

        print("Genesis block ID:", genesis.id)

        let headers = NetworkMessage(HeadersMessage(headers: [genesis]), magicBytes: magic)
        print("headers:", headers.command.rawValue)
        print("  serialized:", Base16.encode(headers.serialized))

        let decoded = try headers.decodedPayload(as: HeadersMessage.self)
        print("  decoded headers:", decoded?.headers.count ?? 0)
        print("  decoded nonce:", decoded?.headers.first?.nonce ?? 0)
    }
}
