import BitcoinBase
import BitcoinCrypto
import Testing

@testable import BitcoinBlockchain

struct TransactionStandardnessTests {
    @Test("maxDatacarrierBytes zero rejects OP_RETURN outputs")
    func datacarrierBudget() throws {
        let pubkey = SecretKey().publicKey
        let tx = Transaction(
            ins: [.init(outpoint: .coinbase)],
            outs: [
                .init(value: 10_000, script: .payToPubkeyHash(pubkey)),
                .init(value: 0, script: Script([.return, .pushBytes([1, 2, 3])])),
            ])

        #expect(throws: Never.self) {
            try tx.isStandard(
                maxDatacarrierBytes: Script.maxOpReturnRelay,
                permitBareMultisig: true,
                dustRelayFeerate: Transaction.dustRelayFee)
        }
        #expect(throws: PolicyViolation.dataCarrierSize) {
            try tx.isStandard(
                maxDatacarrierBytes: 0,
                permitBareMultisig: true,
                dustRelayFeerate: Transaction.dustRelayFee)
        }
    }

    @Test("High-bit versions and post-2038 lock times are handled without trapping")
    func highBitVersionAndLocktime() throws {
        let tx = Transaction(
            version: .init(rawValue32: 0x8000_0000), locktime: .init(rawValue32: 0x8000_0000),
            ins: [.init(outpoint: .coinbase, sequence: .final)],
            outs: [.init(value: 10_000, script: .payToPubkeyHash(SecretKey().publicKey))])
        #expect(tx.version > .v3)
        #expect(tx.isFinal(blockHeight: 0, blockTime: 0))
        #expect(throws: PolicyViolation.transactionVersion) {
            try tx.isStandard(
                maxDatacarrierBytes: Script.maxOpReturnRelay,
                permitBareMultisig: true,
                dustRelayFeerate: Transaction.dustRelayFee)
        }
    }

    @Test("dustRelayFeerate participates in dust policy")
    func dustRelayFeerate() throws {
        let pubkey = SecretKey().publicKey
        let tx = Transaction(
            ins: [.init(outpoint: .coinbase)],
            outs: [
                .init(value: 1_000, script: .payToPubkeyHash(pubkey)),
                .init(value: 1_000, script: .payToPubkeyHash(pubkey)),
            ])

        #expect(throws: Never.self) {
            try tx.isStandard(
                maxDatacarrierBytes: Script.maxOpReturnRelay,
                permitBareMultisig: true,
                dustRelayFeerate: Transaction.dustRelayFee)
        }
        #expect(throws: PolicyViolation.tooManyDustOutputs) {
            try tx.isStandard(
                maxDatacarrierBytes: Script.maxOpReturnRelay,
                permitBareMultisig: true,
                dustRelayFeerate: .init(satoshisPerKilovirtualByte: 10_000))
        }
    }
}
