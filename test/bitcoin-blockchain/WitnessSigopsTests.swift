import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBlockchain

/// Bug 5 of the consensus review (GHSA-rp3f-p4vj-76xc): witness sigop counting had the P2WPKH and P2WSH
/// program sizes swapped. Bitcoin Core counts a pay-to-witness-public-key-hash input as a single sigop —
/// regardless of the public key's bytes — and a pay-to-witness-script-hash input as the witness script's own
/// sigops.
struct WitnessSigopsTests {
    @Test("Witness sigop cost: P2WPKH counts 1, P2WSH counts the witness script's sigops")
    func witnessSigopCounting() {
        let dummyTx = Transaction(ins: [], outs: [])
        let fakeSig = [UInt8](repeating: 0xab, count: 64)

        // A "public key" whose every byte is `OP_CHECKSIG`: parsed as a script it would count 33 sigops, which
        // is exactly the confusion between the two witness program sizes that must not happen.
        let craftedKey = [UInt8](repeating: 0xac, count: 33)

        // P2WPKH: a version 0, 20-byte witness program.
        let p2wpkhTx = Transaction(
            ins: [
                .init(
                    outpoint: Outpoint(tx: dummyTx.id, out: 0)!,
                    witness: .init([fakeSig, craftedKey]))
            ], outs: [])
        let p2wpkhPrevout = TransactionOutput(
            value: 0, script: Script([.zero, .pushBytes([UInt8](repeating: 0x21, count: 20))]))
        #expect(p2wpkhTx.sigopCost(prevouts: [p2wpkhPrevout], options: .standard) == 1)

        // P2WSH: a version 0, 32-byte witness program; the witness script carries 5 `OP_CHECKSIG`s.
        let witnessScript = Script([.checkSig, .checkSig, .checkSig, .checkSig, .checkSig])
        let p2wshTx = Transaction(
            ins: [
                .init(
                    outpoint: Outpoint(tx: dummyTx.id, out: 0)!,
                    witness: .init([fakeSig, witnessScript.data]))
            ], outs: [])
        let p2wshPrevout = TransactionOutput(
            value: 0, script: Script([.zero, .pushBytes([UInt8](repeating: 0x21, count: 32))]))
        #expect(p2wshTx.sigopCost(prevouts: [p2wshPrevout], options: .standard) == 5)
    }
}
