import ArgumentParser
import BitcoinBase
import BitcoinBlockchain
import BitcoinTransport
import Foundation

/// The two in-process nodes: Alice's (empty chain) and Bob's (3 pre-mined blocks).
enum Nodes {
    static func make(bobBlocks: Int = 0) async throws -> (alice: NodeService, bob: NodeService, alicePeer: PeerID, bobPeer: PeerID, aliceChain: BlockchainService, bobChain: BlockchainService) {
        let aliceChain = try await BlockchainService()
        let alice = await NodeService(blockchain: aliceChain, config: .init(network: .regtest))
        let bobPeer = await alice.addPeer(incoming: false)

        let bobChain = try await BlockchainService()
        // Mined at the current time: a chain whose tip is older than 24 hours
        // stays in initial block download, and nodes in IBD don't serve blocks.
        if bobBlocks > 0 {
            _ = try await bobChain.generateBlocks(bobBlocks, to: .payToPubkeyHash(DemoKeys.alice.publicKey))
        }
        let bob = await NodeService(blockchain: bobChain, config: .init(network: .regtest))
        let alicePeer = await bob.addPeer()

        return (alice, bob, alicePeer, bobPeer, aliceChain, bobChain)
    }

    /// Relays every pending message between the two nodes, printing each one, until the exchange goes quiet.
    static func relay(
        _ alice: NodeService, _ bob: NodeService, alicePeer: PeerID, bobPeer: PeerID
    ) async throws {
        var idle = 0
        while idle < 100 {
            if let message = await alice.popMessage(for: bobPeer) {
                idle = 0
                print("alice -> bob:", message.command.rawValue)
                try await bob.processMessage(message, from: alicePeer)
            } else if let message = await bob.popMessage(for: alicePeer) {
                idle = 0
                print("bob -> alice:", message.command.rawValue)
                try await alice.processMessage(message, from: bobPeer)
            } else {
                idle += 1
                await Task.yield()
            }
        }
    }
}
