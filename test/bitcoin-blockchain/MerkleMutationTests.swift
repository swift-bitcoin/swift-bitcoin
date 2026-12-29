import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBlockchain

/// Bug 6 of the consensus review (GHSA-rp3f-p4vj-76xc): a merkle-mutated block (CVE-2012-2459) passed the
/// merkle check, was stored, and the failed connect latched validation for good. A transaction list with a
/// duplicated tail can share the merkle root of the honest one; Bitcoin Core rejects the body
/// (`bad-txns-duplicate`) without invalidating the header, so the honest block is still accepted afterwards.
struct MerkleMutationTests {
    @Test("A merkle-mutated block is rejected and the honest block still connects")
    func merkleMutatedBlock() async throws {
        let secretKey = SecretKey()
        let pubkey = secretKey.publicKey

        let alice = try await BlockchainService()

        // Mine past the coinbase maturity so two early coinbases can be spent in one block.
        for _ in 0..<101 {
            try await alice.generateBlock(to: .payToPubkeyHash(pubkey))
        }

        // Two spends of different coinbases, so the next block holds three transactions: coinbase, a and b.
        for height in 1...2 {
            let coinbase = try #require(await alice.block(at: height)).txs[0]
            let prevout = coinbase.outs[0]

            let unsignedTx = Transaction(
                ins: [.init(outpoint: coinbase.outpoint(0))],
                outs: [.init(value: prevout.value - 1000, script: .payToPubkeyHash(pubkey))])

            let sighash = try unsignedTx.legacySignatureHash(input: 0, sighashType: .all, scriptCode: prevout.script)
            let sigData = ECDSASignature.Extended(secretKey.ecdsaSignature(forHash: sighash), sighashType: .all)
                .serialized
            let signedTx = Transaction(
                version: unsignedTx.version, locktime: unsignedTx.locktime,
                ins: [
                    .init(
                        outpoint: coinbase.outpoint(0),
                        script: .init([.pushBytes(sigData), .pushBytes(pubkey.data)]))
                ],
                outs: unsignedTx.outs)
            try await alice.addTransaction(signedTx)
        }

        let honestBlock = try await alice.generateBlock(to: .payToPubkeyHash(pubkey))
        #expect(honestBlock.txs.count == 3)

        // The duplicate-tail mutation: `(coinbase, a, b)` and `(coinbase, a, b, b)` share a merkle root.
        let mutatedBlock = Block(
            version: honestBlock.version, previous: honestBlock.previous, merkleRoot: honestBlock.merkleRoot,
            time: honestBlock.time, compactTarget: honestBlock.compactTarget, nonce: honestBlock.nonce,
            txs: honestBlock.txs + [honestBlock.txs[2]])!
        #expect(
            MerkleRoot(transactionIdentifiers: mutatedBlock.txs.map(\.id)) == honestBlock.merkleRoot)

        // A second node, synchronized up to — but excluding — the last block.
        let bob = try await BlockchainService()
        for height in 1...101 {
            let block = try #require(await alice.block(at: height))
            try await bob.processHeaders([block.header])
            try await bob.processBlock(block)
        }
        try await bob.processHeaders([honestBlock.header])
        await #expect(bob.headerHeight == 102)
        await #expect(bob.height == 101)

        // The mutated body is rejected — without invalidating the header, which stays valid for the honest one.
        await #expect(throws: BlockchainError.mutatedMerkleRoot) {
            try await bob.processBlock(mutatedBlock)
        }

        // The honest block is still accepted and connects.
        try await bob.processBlock(honestBlock)
        await #expect(bob.height == 102)
    }
}
