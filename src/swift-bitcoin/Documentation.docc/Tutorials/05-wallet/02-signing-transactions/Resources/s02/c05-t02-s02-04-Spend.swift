import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinWallet
import Foundation

struct Spend: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Build, sign and verify a single-key spend for any script type.")

    @Option(help: "The output type to spend: legacy, segwit or taproot.")
    var type: SpendType = .segwit

    enum SpendType: String, CaseIterable, ExpressibleByArgument {
        case legacy, segwit, taproot
    }

    func run() throws {
        let alice = DemoKeys.alice
        let bob = DemoKeys.bob

        let lockingScript: Script = switch type {
        case .legacy: .payToPubkeyHash(alice.publicKey)
        case .segwit: .payToWitnessPubkeyHash(alice.publicKey)
        case .taproot: .payToTaproot(internalKey: alice.publicKey)
        }

        // A simulated funding transaction paying Alice 100,000 sats.
        let funding = Transaction(
            version: .v1,
            ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 100_000, script: lockingScript)])
        let prevout = funding.outs[0]
        let outpoint = funding.outpoint(0)
        print("Funding txid:", funding.id)
        print("Outpoint:", "\(outpoint.txID):\(outpoint.out)")
        print("Prevout script:", prevout.script.asm())

        // The unsigned spend pays Bob 99,000 sats; the difference is the fee.
        var tx = Transaction(
            version: .v2,
            ins: [.init(outpoint: outpoint)],
            outs: [.init(value: 99_000, script: .payToPubkeyHash(bob.publicKey))])
        print("Unsigned txid:", tx.id)

        // One call signs the input for whichever script type the prevout uses.
        var signer = TransactionSigner(tx: tx, prevouts: [prevout])
        tx = try signer.sign(input: 0, with: alice)

        print("Signed txid:", tx.id)
        print("Signed wtxid:", tx.witnessID)
        print("ScriptSig:", tx.ins[0].script.asm())
        print("Witness items:", tx.ins[0].witness.stack.count)
        print("Weight:", tx.weight, "Virtual size:", tx.virtualSize)
        print("Serialized bytes:", tx.serialized.count)

        // Verify against the funding output — and against a tampered copy.
        let decoded = try Transaction(tx.serialized)
        do {
            try decoded.verifyScripts(prevouts: [prevout], config: .standard)
            print("Verification: passed")
        } catch {
            print("Verification: failed (\(error))")
        }
        var tampered = decoded
        tampered.outs[0].value -= 1
        do {
            try tampered.verifyScripts(prevouts: [prevout], config: .standard)
            print("Tampered verification: passed")
        } catch {
            print("Tampered verification: failed (\(error))")
        }
    }
}
