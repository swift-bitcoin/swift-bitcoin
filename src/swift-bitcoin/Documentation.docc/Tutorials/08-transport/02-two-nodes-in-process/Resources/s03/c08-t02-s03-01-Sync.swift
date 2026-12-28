import ArgumentParser
import BitcoinBlockchain
import BitcoinTransport
import Foundation

struct Sync: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Shake hands and let Alice sync Bob's three blocks.")

    func run() async throws {
        let (alice, bob, alicePeer, bobPeer, aliceChain, bobChain) = try await Nodes.make(bobBlocks: 3)
        await alice.connect(bobPeer)
        try await Nodes.relay(alice, bob, alicePeer: alicePeer, bobPeer: bobPeer)

        let aliceHeight = await aliceChain.height
        let bobHeight = await bobChain.height
        print("Alice height:", aliceHeight)
        print("Bob height:", bobHeight)
    }
}
