import ArgumentParser
import BitcoinBase
import BitcoinBlockchain
import Foundation

struct Inspect: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Mine deterministically up to a height and inspect the block at that height.")

    @Argument(help: "The height of the block to inspect.")
    var height: Int

    @Option(help: "The block time as a Unix timestamp (seconds).")
    var timestamp: Int = 1_767_225_600 // 2026-01-01 00:00:00 UTC

    func run() async throws {
        guard height > 0 else {
            throw ValidationError("The height must be at least 1.")
        }
        let chain = try await BlockchainService()
        let script = Script.payToPubkeyHash(DemoKeys.alice.publicKey)
        let blockTime = Date(timeIntervalSince1970: TimeInterval(timestamp))
        _ = try await chain.generateBlocks(height, to: script, blockTime: blockTime)

        guard let block = await chain.block(at: height) else {
            throw ValidationError("No block at height \(height).")
        }
        print("ID:", block.id)
        print("Previous:", block.previous)
        print("Merkle root:", block.merkleRoot)
        print("Transactions:", block.txs.count)
    }
}
