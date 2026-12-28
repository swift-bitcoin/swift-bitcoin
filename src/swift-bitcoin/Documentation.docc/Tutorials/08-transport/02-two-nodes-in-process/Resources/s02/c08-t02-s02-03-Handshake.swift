import ArgumentParser
import BitcoinBlockchain
import BitcoinTransport
import Foundation

struct Handshake: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Shake hands between the two nodes, message by message.")

    func run() async throws {
        let (alice, bob, alicePeer, bobPeer, aliceChain, bobChain) = try await Nodes.make()

        // Initiating a connection queues the first handshake messages.
        await alice.connect(bobPeer)

        // The first of them is always a version.
        guard let version = await alice.popMessage(for: bobPeer) else {
            throw ValidationError("No version message was queued.")
        }
        print("alice -> bob:", version.command.rawValue)

        let aliceHeight = await aliceChain.height
        let bobHeight = await bobChain.height
        print("Alice height:", aliceHeight)
        print("Bob height:", bobHeight)
    }
}
