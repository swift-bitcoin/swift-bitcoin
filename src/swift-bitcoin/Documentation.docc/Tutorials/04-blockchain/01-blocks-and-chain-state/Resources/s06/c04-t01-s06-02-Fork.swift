import ArgumentParser
import BitcoinBase
import BitcoinBlockchain
import Foundation

struct Fork: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Create a competing chain and watch a reorganization unfold.")

    func run() async throws {
        // Chain A mines 3 blocks starting at 2026-01-01 00:00:00 UTC…
        let timeA = Date(timeIntervalSince1970: 1_767_225_600)
        // …and chain B mines 2 blocks 100 seconds later, paying a different key.
        let timeB = Date(timeIntervalSince1970: 1_767_225_700)
        let scriptA = Script.payToPubkeyHash(DemoKeys.alice.publicKey)
        let scriptB = Script.payToPubkeyHash(DemoKeys.bob.publicKey)

        let chainA = try await BlockchainService()
        let chainB = try await BlockchainService()

        _ = try await chainA.generateBlocks(3, to: scriptA, blockTime: timeA)
        let heightA = await chainA.height
        let tipA = await chainA.tip
        print("Chain A height:", heightA, "tip:", tipA)

        _ = try await chainB.generateBlocks(2, to: scriptB, blockTime: timeB)
        let heightB = await chainB.height
        let tipB = await chainB.tip
        print("Chain B height:", heightB, "tip:", tipB)

        // Deliver chain A's blocks to chain B: a competing branch appears,
        // and once it grows longer, chain B reorganizes onto it.
        for height in 1...3 {
            guard let block = await chainA.block(at: height) else { continue }
            try await chainB.processBlock(block)
            let currentHeight = await chainB.height
            let tips = await chainB.chainTips.map { "\($0.height):\($0.status)" }
            print("After block \(height): height=\(currentHeight) tips=\(tips)")
        }

        let newTip = await chainB.tip
        print("Chain B tip now:", newTip, "(matches chain A:", newTip == tipA, ")")

        // Disconnecting the best block leaves it as a stale tip.
        try await chainB.undoLastBlock()
        let heightAfterUndo = await chainB.height
        let tipsAfterUndo = await chainB.chainTips.map { "\($0.height):\($0.status)" }
        print("After undo: height=\(heightAfterUndo) tips=\(tipsAfterUndo)")
    }
}
