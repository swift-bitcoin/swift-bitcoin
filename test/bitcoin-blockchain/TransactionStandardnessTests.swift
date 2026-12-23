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
