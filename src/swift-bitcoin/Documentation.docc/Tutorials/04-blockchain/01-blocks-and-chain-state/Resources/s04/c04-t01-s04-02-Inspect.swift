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
        print("Version:", block.version)
        print("Previous:", block.previous)
        print("Merkle root:", block.merkleRoot)
        print("Time:", Int(block.time.timeIntervalSince1970))
        print("Compact target (nBits):", String(format: "%08x", block.compactTarget))
        print("Target:", block.target.map(String.init) ?? "invalid encoding")
        print("Nonce:", block.nonce)
        print("Transactions:", block.txs.count)
        print("Weight:", block.weight)

        let powLimit = await chain.params.powLimit
        let meetsTarget = block.id.satisfiesProofOfWork(compact: block.compactTarget, powLimit: powLimit)
        print("Proof of work valid:", meetsTarget)

        let coinbase = block.txs[0]
        print("Coinbase ID:", coinbase.id)
        print("Coinbase outputs:", coinbase.outs.count)
        print("Coinbase amount:", coinbase.outs[0].value.satoshis)
        print("Coinbase script:", coinbase.outs[0].script.asm())
        print("Witness commitment:", coinbase.outs[1].script.asm())
    }
}
