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
    }
}
