import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinMiniscript
import Foundation

struct Spend: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Spend a P2WSH output of the compiled demo policy with the Miniscript satisfier.")

    @Flag(help: "Spend through the timelock branch: Bob's key after 144 blocks.")
    var timelock = false

    func run() throws {
        let miniscript = try Workflow.miniscript
        let witnessScript = Script(miniscript.compiled)
        print("Witness script:", witnessScript.asm())

        let prevout = TransactionOutput(value: 100_000, script: .payToWitnessScriptHash(witnessScript))
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [prevout])
        let sequence = Transaction.Input.Sequence(rawValue: timelock ? 144 : 0xffff_fffe)!
        var tx = Transaction(
            version: .v2,
            ins: [.init(outpoint: funding.outpoint(0), sequence: sequence)],
            outs: [.init(value: 99_000, script: .payToPubkeyHash(DemoKeys.bob.publicKey))])
        print("Spending outpoint:", "\(funding.outpoint(0).txID):\(funding.outpoint(0).out)")

        let sighash = try tx.segwitSignatureHash(
            input: 0, sighashType: .all, scriptCode: witnessScript, prevout: prevout)
        let secret = timelock ? DemoKeys.bob : DemoKeys.alice
        let signature = ECDSASignature.Extended(
            secret.ecdsaSignature(forHash: sighash), sighashType: .all
        ).serialized

        let satisfier = Satisfier(
            signatures: [secret.publicKey: signature], preimages: [], sequence: sequence, locktime: tx.locktime)
        let satisfaction = try miniscript.satisfaction(using: satisfier)
        print("Branch:", timelock ? "timelock (Bob, 144 blocks)" : "immediate (Alice)")
        print("Witness elements (script excluded):", satisfaction.witness.count)

        tx.ins[0].witness = .init(satisfaction.witness + [witnessScript.serialized])
        print("Transaction txid:", tx.id)
        print("Witness items (with script):", tx.ins[0].witness.stack.count)
        do {
            try tx.verifyScripts(prevouts: [prevout], config: .standard)
            print("Verification: passed")
        } catch {
            print("Verification: failed (\(error))")
        }
    }
}
