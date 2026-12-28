import ArgumentParser
import BitcoinBase
import BitcoinBlockchain
import Foundation

struct Mine: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Mine deterministic regtest blocks to a demo address.")

    @Argument(help: "The number of blocks to mine.")
    var count: Int = 3

    @Option(help: "The block time as a Unix timestamp (seconds).")
    var timestamp: Int = 1_767_225_600 // 2026-01-01 00:00:00 UTC

    func run() async throws {
        let chain = try await BlockchainService()
        let script = Script.payToPubkeyHash(DemoKeys.alice.publicKey)
        let blockTime = Date(timeIntervalSince1970: TimeInterval(timestamp))

        let ids = try await chain.generateBlocks(count, to: script, blockTime: blockTime)
        for (index, id) in ids.enumerated() {
            print("Block \(index + 1):", id)
        }

        let height = await chain.height
        print("Height:", height)
        let tip = await chain.tip
        print("Tip:", tip)
        let difficulty = await chain.difficulty
        print("Difficulty:", difficulty)
        let chainwork = await chain.chainwork
        print("Chainwork:", chainwork)

        if let lastID = ids.last, let info = await chain.blockInfo(for: lastID) {
            print("Last block confirmations:", info.confirmations)
            print("Last block status:", info.status)
        }
    }
}
