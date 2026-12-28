import ArgumentParser
import BitcoinBase
import BitcoinBlockchain
import BitcoinCrypto
import BitcoinWallet
import Foundation

struct Pay: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Mine to maturity, spend the coinbase through the mempool, and confirm it in a block.")

    func run() async throws {
        // The chain, and the script every coinbase pays: Alice's P2WPKH.
        let chain = try await BlockchainService()
        let coinbaseScript = Script.payToWitnessPubkeyHash(DemoKeys.alice.publicKey)

        // 101 blocks: the first coinbase reaches maturity (100 confirmations) at height 100.
        _ = try await chain.generateBlocks(101, to: coinbaseScript)
        print("Chain height:", await chain.height)
        let maturity = await chain.params.coinbaseMaturity
        print("Coinbase maturity:", maturity, "blocks")

        // The coinbase of block 1, and its unspent output.
        guard let block1 = await chain.block(at: 1) else {
            throw ValidationError("No block at height 1.")
        }
        let coinbase = block1.txs[0]
        let outpoint = coinbase.outpoint(0)
        guard let utxo = try await chain.unspentOutput(for: outpoint) else {
            throw ValidationError("No unspent coinbase output.")
        }
        print("Coinbase txid:", coinbase.id)
        print("Value:", utxo.output.value.satoshis, "sats at height", utxo.height)
        let height = await chain.height
        print("Confirmations:", height - utxo.height + 1, "— mature:", height - utxo.height + 1 >= maturity)
    }
}
