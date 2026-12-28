import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinWallet
import Foundation

struct Multisig: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Sign a 2-of-3 Pay-to-Witness-Script-Hash spend with two of three keys.")

    func run() throws {
        let alice = DemoKeys.alice
        let bob = DemoKeys.bob
        let carol = DemoKeys.carol
        let keys = [alice, bob, carol]

        // A 2-of-3 multisig script, wrapped in P2WSH.
        guard let multisigScript = Script.payToMultisig(2, of: keys.map(\.publicKey)) else {
            throw ValidationError("Could not build the multisig script.")
        }
        let lockingScript = Script.payToWitnessScriptHash(multisigScript)

        // A simulated funding transaction paying the multisig output 100,000 sats.
        let funding = Transaction(
            version: .v1,
            ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 100_000, script: lockingScript)])
        let prevout = funding.outs[0]
        let outpoint = funding.outpoint(0)
        print("Funding txid:", funding.id)
        print("Outpoint:", "\(outpoint.txID):\(outpoint.out)")
        print("Witness script:", multisigScript.asm())

        // The unsigned spend pays Bob 99,000 sats; the difference is the fee.
        var tx = Transaction(
            version: .v2,
            ins: [.init(outpoint: outpoint)],
            outs: [.init(value: 99_000, script: .payToPubkeyHash(bob.publicKey))])
        print("Unsigned txid:", tx.id)

        // Two signatures suffice: Alice's and Carol's, in script key order.
        var signer = TransactionSigner(tx: tx, prevouts: [prevout])
        tx = try signer.sign(input: 0, witnessScript: multisigScript, with: [alice, carol])

        print("Signed txid:", tx.id)
        print("Signed wtxid:", tx.witnessID)
        print("Witness items:", tx.ins[0].witness.stack.count)
        print("Weight:", tx.weight, "Virtual size:", tx.virtualSize)
        print("Serialized bytes:", tx.serialized.count)

        let decoded = try Transaction(tx.serialized)
        do {
            try decoded.verifyScripts(prevouts: [prevout], config: .standard)
            print("Verification: passed")
        } catch {
            print("Verification: failed (\(error))")
        }
    }
}
