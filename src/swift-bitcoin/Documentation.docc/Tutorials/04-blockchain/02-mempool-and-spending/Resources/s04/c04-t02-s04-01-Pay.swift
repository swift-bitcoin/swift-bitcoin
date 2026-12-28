import ArgumentParser
import BitcoinBase
import BitcoinBlockchain
import BitcoinCrypto
import BitcoinWallet
import Foundation

struct Pay: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Mine to maturity, spend the coinbase through the mempool, and confirm it in a block.")

    @Flag(help: "Try spending an immature coinbase instead, to watch the mempool reject it.")
    var early = false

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

        if early {
            // The freshest coinbase, from block 101: one confirmation only.
            guard let block101 = await chain.block(at: 101) else {
                throw ValidationError("No block at height 101.")
            }
            let fresh = block101.txs[0]
            let freshOutpoint = fresh.outpoint(0)
            print("Fresh coinbase txid:", fresh.id)
            let tx = try Self.spend(outpoint: freshOutpoint, prevout: utxo.output)
            do {
                try await chain.addTransaction(tx)
                print("Mempool: accepted (unexpectedly!)")
            } catch {
                print("Mempool: rejected (\(error))")
            }
            return
        }

        // The spend: 99,000 sats to Bob, the rest is the fee.
        var tx = try Self.spend(outpoint: outpoint, prevout: utxo.output)
        print("Spend txid:", tx.id)
        print("Fee:", try Self.fee(of: tx, prevout: utxo.output).satoshis, "sats")

        // Sign it — the wallet layer knows P2WPKH — and hand it to the mempool.
        var signer = TransactionSigner(tx: tx, prevouts: [utxo.output])
        tx = try signer.sign(input: 0, with: DemoKeys.alice)
        try await chain.addTransaction(tx)
        print("Mempool size:", await chain.mempool.count)
        if let entry = await chain.mempoolEntry(for: tx.id) {
            print("Mempool entry fee:", entry.fee.satoshis, "sats, virtual size:", entry.virtualSize, "vbytes")
        }

        // One more block: the miner claims the fee and the mempool empties.
        _ = try await chain.generateBlock(to: coinbaseScript)
        let newHeight = await chain.height
        print("Confirmed at height:", newHeight)
        print("Mempool size:", await chain.mempool.count)
        guard let confirming = await chain.block(at: newHeight) else {
            throw ValidationError("No block at the new height.")
        }
        print("Block transactions:", confirming.txs.count)

        // Bob's output is now an unspent coin of the new tip.
        let bobOutpoint = tx.outpoint(0)
        if let bobUtxo = try await chain.unspentOutput(for: bobOutpoint) {
            print("Bob's UTXO:", bobUtxo.output.value.satoshis, "sats at height", bobUtxo.height,
                  "(coinbase:", bobUtxo.isCoinbase ? "yes)" : "no)")
        }
    }

    /// The unsigned spend of `prevout` to Bob's P2WPKH, leaving 1,000 sats as the fee.
    static func spend(outpoint: Outpoint, prevout: TransactionOutput) throws -> Transaction {
        Transaction(
            version: .v2,
            ins: [.init(outpoint: outpoint)],
            outs: [.init(value: 4_999_999_000, script: .payToWitnessPubkeyHash(DemoKeys.bob.publicKey))])
    }

    /// The fee: what the prevout paid minus what the spend pays out.
    static func fee(of tx: Transaction, prevout: TransactionOutput) throws -> Amount {
        try prevout.value - tx.valueOut
    }
}
