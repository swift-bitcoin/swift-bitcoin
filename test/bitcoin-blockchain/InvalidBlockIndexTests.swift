import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBlockchain

/// The review's item-6 follow-up: a block whose transactions are known but fail to connect was retried forever
/// instead of being marked invalid. Bitcoin Core marks such blocks invalid, rejects headers building on them,
/// and moves on.
struct InvalidBlockIndexTests {
    @Test("A block that fails to connect is marked invalid and validation moves on")
    func connectFailureMarksInvalid() async throws {
        let secretKey = SecretKey()
        let pubkey = secretKey.publicKey

        let alice = try await BlockchainService()
        try await alice.generateBlock(to: .payToPubkeyHash(pubkey))
        try await alice.generateBlock(to: .payToPubkeyHash(pubkey))
        let honest1 = try #require(await alice.block(at: 1))
        let honest2 = try #require(await alice.block(at: 2))

        // A node synchronized up to the first block only.
        let bob = try await BlockchainService()
        try await bob.processHeaders([honest1.header])
        try await bob.processBlock(honest1)
        await #expect(bob.height == 1)

        // A second block carrying a transaction that passes the context-free checks — so it is stored as
        // merkle-checked — but spends an output that doesn't exist, which only connecting catches.
        let ghost = Transaction(ins: [.init(outpoint: .coinbase)], outs: [.init(value: 0)])
        let badTx = Transaction(
            ins: [.init(outpoint: Outpoint(tx: ghost.id, out: 0)!)], outs: [.init(value: 0)])

        // The coinbase's witness commitment must commit to the modified transaction list's witness root, and
        // the block's merkle root to the modified coinbase's identifier.
        var coinbase = honest2.txs[0]
        let unmodifiedTxs = [coinbase, badTx]
        let witnessMerkleRoot = calculateWitnessMerkleRoot(unmodifiedTxs)
        let reserved = try #require(Hash256([UInt8](coinbase.ins[0].witness.stack.first!)))
        let commitmentOutputIndex = try #require(
            coinbase.outs.firstIndex { $0.script.isWitnessCommitment })
        coinbase.outs[commitmentOutputIndex].script = .witnessCommitment(
            witnessMerkleRoot: witnessMerkleRoot, witnessReservedValue: reserved)

        let badTxs = [coinbase, badTx]
        let root = MerkleRoot(transactionIdentifiers: badTxs.map(\.id))
        let params = ConsensusParams.swiftTesting
        var mined: Block?
        for nonce in UInt32(0)... {
            guard
                let candidate = Block(
                    version: honest2.version, previous: honest2.previous, merkleRoot: root, time: honest2.time,
                    compactTarget: honest2.compactTarget, nonce: nonce, txs: badTxs)
            else { continue }
            if candidate.id.satisfiesProofOfWork(compact: candidate.compactTarget, powLimit: params.powLimit) {
                mined = candidate
                break
            }
        }
        let bad2 = try #require(mined)

        // Connecting fails, but the block is marked invalid instead of wedging validation: processing
        // completes without an error and the chain is no worse off.
        try await bob.processBlock(bad2)
        await #expect(bob.height == 1)

        // The block is known-invalid now: submitting it again fails, and headers building on it are rejected.
        await #expect(throws: BlockchainError.invalidBlockAlreadyExists) {
            try await bob.processBlock(bad2)
        }

        var minedHeader: Block?
        for nonce in UInt32(0)... {
            guard
                let candidate = Block(
                    version: bad2.version, previous: bad2.id, merkleRoot: bad2.merkleRoot, time: bad2.time,
                    compactTarget: bad2.compactTarget, nonce: nonce, txs: [])
            else { continue }
            if candidate.id.satisfiesProofOfWork(compact: candidate.compactTarget, powLimit: params.powLimit) {
                minedHeader = candidate
                break
            }
        }
        let bad3 = try #require(minedHeader)
        await #expect(throws: BlockchainError.headerPartOfInvalidChain) {
            try await bob.processHeaders([bad3.header])
        }
    }
}
