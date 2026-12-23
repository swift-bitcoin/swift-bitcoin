import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBlockchain // @testable for sigHash(), SigHashType

struct BlockchainServiceTests {
    /// Tests synchronizing blocks between two blockchains.
    @Test("Dual blockchain synchronization")
    func dualBlockchainSync() async throws {
        let secretKey = SecretKey()
        let pubkey = secretKey.publicKey

        let alice = try await BlockchainService()
        let block1_ = try await alice.generateBlock(to: .payToPubkeyHash(pubkey))
        let header1 = block1_.header

        let bob = try await BlockchainService()

        try await bob.processHeaders([header1])
        await #expect(bob.headerHeight == 1)

        let bobMissingBlockIDs = await bob.nextMissingBlocks(max: 2)
        #expect(bobMissingBlockIDs == [header1.id])

        let bobMissingBlocks = await alice.blocks(matching: bobMissingBlockIDs)
        let bobMissingBlock = bobMissingBlocks[0]
        let block1 = try #require(await alice.block(at: 1))
        #expect(bobMissingBlocks.count == 1 && bobMissingBlock == block1_ && bobMissingBlock.txs == block1.txs)

        try await bob.processBlock(block1)
        await #expect(bob.height == 1)
    }

    /// Tests synchronizing blocks between two blockchains.
    @Test("Blockchain synchronization with traffic limit")
    func trafficLimitBlockchainSync() async throws {
        let secretKey = SecretKey()
        let pubkey = secretKey.publicKey

        let alice = try await BlockchainService()

        let bob = try await BlockchainService()
        try await bob.generateBlock(to: .payToPubkeyHash(pubkey))

        // TODO-015: Require strictly increasing timestamps in regtest blocks
        try await bob.generateBlock(to: .payToPubkeyHash(pubkey))
        try await bob.generateBlock(to: .payToPubkeyHash(pubkey))

        let aliceLocator = await alice.blockLocator()
        #expect(aliceLocator.count == 1)

        let bobHeaders = await bob.headers(matching: aliceLocator)
        #expect(bobHeaders.count == 3)

        try await alice.processHeaders(bobHeaders)
        await #expect(alice.headerHeight == 3)
        await #expect(alice.height == 0)

        let aliceMissing = await alice.nextMissingBlocks(max: 2)
        #expect(aliceMissing.count == 2)

        let bobBlocks1to2 = await bob.blocks(matching: aliceMissing)
        #expect(bobBlocks1to2.count == 2)

        try await alice.processBlock(bobBlocks1to2[0])
        await #expect(alice.headerHeight == 3)
        await #expect(alice.height == 1)

        try await alice.processBlock(bobBlocks1to2[1])
        await #expect(alice.headerHeight == 3)
        await #expect(alice.height == 2)

        let aliceMissing2 = await alice.nextMissingBlocks(max: 2)
        #expect(aliceMissing2.count == 1)

        let bobBlocks3to3 = await bob.blocks(matching: aliceMissing2)
        #expect(bobBlocks3to3.count == 1)

        try await alice.processBlock(bobBlocks3to3[0])
        await #expect(alice.headerHeight == 3)
        await #expect(alice.height == 3)
    }

    /// Tests mining empty blocks, spending a coinbase transaction and mine again.
    @Test("Mine and spend") func mineAndSpend() async throws {
        // Generate a secret key, corresponding public key, hash and address.
        let secretKey = SecretKey()
        let pubkey = secretKey.publicKey

        // Instantiate a fresh Bitcoin service (regtest).
        let blockchain = try await BlockchainService()

        // Mine 100 blocks so block 1's coinbase output reaches maturity.
        for _ in 0..<100 {
            try await blockchain.generateBlock(to: Script.payToPubkeyHash(pubkey))
        }

        // Grab block 1's coinbase transaction and output.
        let previousTx = await blockchain.block(at: 1)!.txs[0]
        let prevout = previousTx.outs[0]

        // Create a new transaction spending from the previous transaction's outpoint.
        let unsignedInput = Transaction.Input(outpoint: previousTx.outpoint(0))

        // Specify the transaction's output. We'll leave 1000 sats on the table to tip miners. We'll re-use the origin address for simplicity.
        let unsignedTx = Transaction(
            ins: [unsignedInput],
            outs: [
                .init(value: 49_99_999_000, script: .payToPubkeyHash(pubkey))
            ])

        // Sign the transaction by first calculating the signature hash.
        let sighash = try unsignedTx.legacySignatureHash(input: 0, sighashType: .all, scriptCode: prevout.script)

        // Obtain the signature using our secret key and append the signature hash type.
        let sig = secretKey.ecdsaSignature(forHash: sighash)
        let sigData = ECDSASignature.Extended(sig, sighashType: .all).serialized

        // Sign our input by including the signature and public key.
        let signedInput = Transaction.Input(
            outpoint: unsignedInput.outpoint,
            sequence: unsignedInput.sequence,
            script: .init([
                .pushBytes(sigData),
                .pushBytes(pubkey.data),
            ]),
            witness: unsignedInput.witness)

        // Put the signed input back into the transaction.
        let signedTx = Transaction(
            version: unsignedTx.version,
            locktime: unsignedTx.locktime,
            ins: [signedInput],
            outs: unsignedTx.outs)

        // Make sure the transaction was signed correctly by verifying the scripts.
        try signedTx.verifyScripts(prevouts: [prevout])

        // Submit the signed transaction to the mempool.
        try await blockchain.addTransaction(signedTx)
        let mempoolBefore = await blockchain.mempool.count
        #expect(mempoolBefore == 1)

        // Let's mine another block to confirm our transaction.
        let lastBlock = try await blockchain.generateBlock(to: .payToPubkeyHash(pubkey))
        let mempoolAfter = await blockchain.mempool.count

        // Verify the mempool is empty once again.
        #expect(mempoolAfter == 0)
        let blocks = await blockchain.headerHeight + 1
        #expect(blocks == 102)
        // Verify our transaction was confirmed in a block.
        #expect(lastBlock.txs[1] == signedTx)
    }

    /// Tests that provably unspendable outputs such as the coinbase witness commitment data carrier are left out of the coin index.
    @Test("Coin index excludes provably unspendable outputs")
    func coinIndexExcludesUnspendableOutputs() async throws {
        let secretKey = SecretKey()
        let pubkey = secretKey.publicKey

        let blockchain = try await BlockchainService()
        let block = try await blockchain.generateBlock(to: .payToPubkeyHash(pubkey))
        let coinbaseTx = block.txs[0]

        // The coinbase transaction includes a BIP141 witness commitment which is an OP_RETURN data carrier output.
        let commitmentOut = coinbaseTx.outs[1]
        #expect(commitmentOut.script.isUnspendable)

        let unspentOutputs = await blockchain.unspentOutputs
        #expect(unspentOutputs[coinbaseTx.outpoint(0)] != nil)
        #expect(unspentOutputs[coinbaseTx.outpoint(1)] == nil)
        #expect(unspentOutputs.values.allSatisfy { !$0.out.script.isUnspendable })

        // Undoing the block must not fail for the outputs which were never indexed.
        try await blockchain.undoLastBlock()
        #expect(await blockchain.unspentOutputs.isEmpty)
    }

    @Test("Difficulty Adjustment")
    func difficultyAdjustment() async throws {
        let consensusParams = ConsensusParams(
            chain: ConsensusParams.swiftTesting.chain,
            magicBytes: 0,
            powLimit: [
                0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
                0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
            ],
            powTargetTimespan: 1 * 1 * 10 * 60, // 10 minutes
            powTargetSpacing: 2 * 60, // 2 minutes
            powAllowMinDifficultyBlocks: true,
            powNoRetargeting: false,
            genesisBlockTime: 1_296_688_602,
            genesisBlockNonce: 2,
            genesisBlockTarget: 0x207f_ffff,
            assumeValid: nil,
            segwitHeight: 0
        )
        let blockchain = try await BlockchainService(params: consensusParams)
        let genesisBlock = await blockchain.genesisBlock

        #expect(consensusParams.powLimit.compact == 0x207f_ffff)
        #expect(consensusParams.powLimit == Target(displayHex: "7f" + String(repeating: "ff", count: 31)))

        #expect(genesisBlock.compactTarget == 0x207f_ffff)
        let genesisDate = genesisBlock.time
        var date = genesisDate
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt

        let pubkey = try #require(
            PublicKey(compressed: [
                0x03, 0x5a, 0xc9, 0xd1, 0x48, 0x78, 0x68, 0xec, 0xa6, 0x4e, 0x93, 0x2a, 0x06, 0xee, 0x8d, 0x6d, 0x2e,
                0x89, 0xd9, 0x86, 0x59, 0xdb, 0x7f, 0x24, 0x74, 0x10, 0xd3, 0xe7, 0x9f, 0x88, 0xf8, 0xd0, 0x05,
            ])) // Testnet p2pkh address  miueyHbQ33FDcjCYZpVJdC7VBbaVQzAUg5
        for i in 1...15 {
            let minutes = if i < 5 { 4 } else if i < 10 { 2 } else { 4 }
            date = calendar.date(byAdding: .minute, value: minutes, to: date)!
            let header = try await blockchain.generateBlock(to: .payToPubkeyHash(pubkey), blockTime: date)
            let expectedTarget =
                if (1...4).contains(i) {
                    0x207f_ffff // 0x7fffff0000000000000000000000000000000000000000000000000000000000
                } else if (5...9).contains(i) {
                    0x1f6d_386d // 0x006d386d00000000000000000000000000000000000000000000000000000000
                } else if (10...14).contains(i) {
                    0x1f57_6057 // 0x0057605700000000000000000000000000000000000000000000000000000000
                } else {
                    0x1f1e_9351 // 0x001e935100000000000000000000000000000000000000000000000000000000
                }
            #expect(header.compactTarget == expectedTarget)
        }
    }
}
