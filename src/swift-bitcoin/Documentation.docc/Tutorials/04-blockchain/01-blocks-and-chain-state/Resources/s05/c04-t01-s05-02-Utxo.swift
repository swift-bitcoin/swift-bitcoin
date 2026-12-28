import ArgumentParser
import BitcoinBase
import BitcoinBlockchain
import Foundation

struct Utxo: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Look up the coinbase UTXO of a mined block and check its maturity.")

    @Argument(help: "The height of the block whose coinbase is queried.")
    var height: Int

    @Argument(help: "The output index of the coinbase transaction.")
    var vout: Int = 0

    @Option(help: "The total number of blocks to mine before the lookup.")
    var blocks: Int?

    @Option(help: "The block time as a Unix timestamp (seconds).")
    var timestamp: Int = 1_767_225_600 // 2026-01-01 00:00:00 UTC

    func run() async throws {
        guard height > 0 else {
            throw ValidationError("The height must be at least 1.")
        }
        let total = blocks ?? height
        let chain = try await BlockchainService()
        let script = Script.payToPubkeyHash(DemoKeys.alice.publicKey)
        let blockTime = Date(timeIntervalSince1970: TimeInterval(timestamp))
        _ = try await chain.generateBlocks(total, to: script, blockTime: blockTime)

        guard let block = await chain.block(at: height) else {
            throw ValidationError("No block at height \(height).")
        }
        let coinbase = block.txs[0]
        let outpoint = coinbase.outpoint(vout)
        print("Outpoint:", "\(outpoint.txID):\(outpoint.out)")

        guard let utxo = try await chain.unspentOutput(for: outpoint) else {
            print("No unspent output at \(outpoint).")
            return
        }
        print("Value:", utxo.output.value.satoshis)
        print("Created at height:", utxo.height)
        print("Is coinbase:", utxo.isCoinbase)

        let currentHeight = await chain.height
        let confirmations = currentHeight - utxo.height + 1
        let maturity = await chain.params.coinbaseMaturity
        print("Confirmations:", confirmations)
        print("Coinbase maturity:", maturity)
        print("Spendable:", confirmations >= maturity)
    }
}
