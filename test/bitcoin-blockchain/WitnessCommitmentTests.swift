import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBlockchain

/// The review's appendix item: the first witness commitment output in the coinbase was used. Bitcoin Core's
/// `GetWitnessCommitmentIndex` uses the last one, ignoring everything before it, so a block may carry a bogus
/// commitment before the real one.
struct WitnessCommitmentTests {
    @Test("The last witness commitment in the coinbase is the one that counts")
    func lastCommitmentWins() async throws {
        let secretKey = SecretKey()
        let pubkey = secretKey.publicKey

        let alice = try await BlockchainService()
        let honest = try await alice.generateBlock(to: .payToPubkeyHash(pubkey))

        // Prepend a bogus witness commitment to the coinbase outputs; the real one stays last.
        var coinbase = honest.txs[0]
        // A structurally valid commitment carrying a value that can never match the block's witness merkle
        // root: `OP_RETURN` pushing the BIP141 tag and 32 one-bytes.
        let bogus = Script([
            .return, .pushBytes([0xaa, 0x21, 0xa9, 0xed] + [UInt8](repeating: 0x01, count: 32)),
        ])
        coinbase.outs.insert(TransactionOutput(value: 0, script: bogus), at: 0)

        // Rebuild the block with the modified coinbase, and mine it: the commitment output list is the only
        // change, so only the merkle root and nonce differ from the honest block.
        let mutatedTxs = [coinbase] + honest.txs.dropFirst()
        let root = MerkleRoot(transactionIdentifiers: mutatedTxs.map(\.id))
        let params = ConsensusParams.swiftTesting
        var mined: Block?
        for nonce in UInt32(0)... {
            guard
                let candidate = Block(
                    version: honest.version, previous: honest.previous, merkleRoot: root, time: honest.time,
                    compactTarget: honest.compactTarget, nonce: nonce, txs: mutatedTxs)
            else { continue }
            if candidate.id.satisfiesProofOfWork(compact: candidate.compactTarget, powLimit: params.powLimit) {
                mined = candidate
                break
            }
        }
        let block = try #require(mined)

        // Core accepts the block: the bogus first commitment is ignored in favor of the last one.
        let bob = try await BlockchainService()
        try await bob.processBlock(block)
        await #expect(bob.height == 1)
    }
}
