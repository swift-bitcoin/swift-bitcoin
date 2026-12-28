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

        // Relay until the exchange goes quiet, then give Alice's background
        // block validation time to finish — which queues the next messages.
        for _ in 1...6 {
            try await Nodes.relay(alice, bob, alicePeer: alicePeer, bobPeer: bobPeer)
            let aliceHeight = await aliceChain.height
            let bobHeight = await bobChain.height
            if aliceHeight == bobHeight { break }
            for _ in 0..<500 { await Task.yield() }
        }

        let aliceHeight = await aliceChain.height
        let bobHeight = await bobChain.height
        let bobTip = await bobChain.tip
        print("Alice height:", aliceHeight)
        print("Bob height:", bobHeight)
        let aliceTip = await aliceChain.tip
        print("Alice tip matches Bob's:", aliceTip == bobTip)
        print("Alice still in initial block download:", await aliceChain.isInitialBlockDownload)
    }
}
