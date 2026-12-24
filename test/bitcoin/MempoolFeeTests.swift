import BitcoinBase
import BitcoinBlockchain
import BitcoinCrypto
import BitcoinWallet
import Testing

/// Checks the mempool's minimum relay fee rate, as Bitcoin Core's `CheckFeeRate`.
struct MempoolFeeTests {
    let key = SecretKey()

    /// Mines a block paying to a taproot key, so spends have a fixed-size signature and so a fixed virtual size.
    func fundedChain(minRelayFeeRate: FeeRate = Transaction.defaultMinRelayFee) async throws -> (
        BlockchainService, coinbase: Transaction
    ) {
        let blockchain = try await BlockchainService(
            params: .swiftTesting, config: .init(minRelayFeeRate: minRelayFeeRate))
        let block = try await blockchain.generateBlock(to: Script.payToTaproot(internalKey: key.xOnlyPublicKey))
        return (blockchain, block.txs[0])
    }

    /// Spends the coinbase output to a taproot key, paying `fee`.
    func spend(_ coinbase: Transaction, fee: Amount) throws -> Transaction {
        let prevout = coinbase.outs[0]
        let tx = Transaction(
            ins: [.init(outpoint: coinbase.outpoint(0))],
            outs: [.init(value: prevout.value - fee, script: .payToTaproot(internalKey: key.xOnlyPublicKey))])
        var signer = TransactionSigner(tx: tx, prevouts: [prevout], sighashType: nil)
        return try signer.sign(input: 0, with: key)
    }

    func isFeeTooLow(_ error: TransactionValidationError?) -> Bool {
        if case .feeTooLow = error { true } else { false }
    }

    @Test("A transaction must pay the minimum relay fee rate for its virtual size")
    func minimumRelayFee() async throws {
        let rate = FeeRate(satoshisPerVirtualByte: 10)
        let (blockchain, coinbase) = try await fundedChain(minRelayFeeRate: rate)

        let virtualSize = try spend(coinbase, fee: .zero).virtualSize
        let minimumFee = rate.fee(forVirtualSize: virtualSize)

        let tooLow = try spend(coinbase, fee: minimumFee - 1)
        #expect(tooLow.virtualSize == virtualSize)
        let error = await #expect(throws: TransactionValidationError.self) {
            try await blockchain.addTransaction(tooLow)
        }
        #expect(isFeeTooLow(error))
        #expect(await blockchain.mempool.isEmpty)
        #expect(await blockchain.mempoolEntry(for: tooLow.id) == nil)

        let enough = try spend(coinbase, fee: minimumFee)
        try await blockchain.addTransaction(enough)
        #expect(await blockchain.mempool == [enough])
        let entry = try #require(await blockchain.mempoolEntry(for: enough.id))
        #expect(entry.fee == minimumFee)
        #expect(entry.virtualSize == virtualSize)
    }

    @Test("The default minimum relay fee rate rejects a transaction that pays no fee")
    func zeroFee() async throws {
        let (blockchain, coinbase) = try await fundedChain()
        #expect(await blockchain.config.minRelayFeeRate == Transaction.defaultMinRelayFee)
        let error = await #expect(throws: TransactionValidationError.self) {
            try await blockchain.addTransaction(try spend(coinbase, fee: .zero))
        }
        #expect(isFeeTooLow(error))
    }

    @Test("A zero minimum relay fee rate accepts a transaction that pays no fee")
    func zeroRate() async throws {
        let (blockchain, coinbase) = try await fundedChain(minRelayFeeRate: .zero)
        let tx = try spend(coinbase, fee: .zero)
        try await blockchain.addTransaction(tx)
        #expect(await blockchain.mempoolEntry(for: tx.id)?.fee == .zero)
    }

    @Test("Mining a transaction removes its mempool entry")
    func entryRemovedWhenMined() async throws {
        let (blockchain, coinbase) = try await fundedChain()
        let tx = try spend(coinbase, fee: 1_000)
        try await blockchain.addTransaction(tx)
        #expect(await blockchain.mempoolEntry(for: tx.id) != nil)

        _ = try await blockchain.generateBlock(to: .payToPubkeyHash(key.publicKey))
        #expect(await blockchain.mempoolEntry(for: tx.id) == nil)
    }

    @Test("The policy virtual size counts each sigop as 20 virtual bytes when that's larger")
    func sigopAdjustedVirtualSize() async throws {
        let (_, coinbase) = try await fundedChain()
        let tx = try spend(coinbase, fee: 1_000)
        #expect(Transaction.bytesPerSigop == 20)
        #expect(tx.virtualSize(sigopCost: 0) == tx.virtualSize)
        #expect(tx.virtualSize(sigopCost: 1) == tx.virtualSize)
        // 1,000 sigops × 20 = 20,000 weight units, far more than the transaction's weight.
        #expect(tx.virtualSize(sigopCost: 1_000) == 5_000)
        #expect(tx.virtualSize(sigopCost: 1_001) == 5_005)
    }
}
