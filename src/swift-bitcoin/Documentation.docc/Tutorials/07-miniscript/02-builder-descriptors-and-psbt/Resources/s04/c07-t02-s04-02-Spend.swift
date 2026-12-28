import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinPSBT
import BitcoinWallet
import Foundation

struct Spend: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Spend the demo descriptor's P2WSH output through a PSBT.")

    @Flag(help: "Spend through the timelock branch: one key after 144 blocks.")
    var timelock = false

    func run() throws {
        let descriptor = try Workflow.descriptor
        guard let outputScript = descriptor.outputScript else {
            throw ValidationError("The descriptor has no single output script.")
        }

        let prevout = TransactionOutput(value: 100_000, script: outputScript)
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [prevout])
        let sequence = Transaction.Input.Sequence(rawValue: timelock ? 144 : 0xffff_fffe)!
        let tx = Transaction(
            version: .v2,
            ins: [.init(outpoint: funding.outpoint(0), sequence: sequence)],
            outs: [.init(value: 99_000, script: .payToWitnessPubkeyHash(DemoKeys.carol.publicKey))])

        var psbt = try PartiallySignedTransaction(tx)
        psbt[input: 0].witnessPreviousOutput = prevout
        try psbt.update(input: 0, with: descriptor)
        print("Witness script:", psbt[input: 0].witnessScript?.asm() ?? "missing")
        print("Derivation paths:", psbt[input: 0].derivationPaths.count)

        let secrets = descriptor.keys.compactMap(\.secretKey)
        if timelock {
            // After 144 blocks, Bob's signature on the right branch suffices.
            try psbt.sign(input: 0, using: secrets[1])
        } else {
            // Any time, Alice's signature on the left branch suffices.
            try psbt.sign(input: 0, using: secrets[0])
        }
        print("Partial signatures:", psbt[input: 0].partialSignatures.count)

        let errors = psbt.finalize()
        guard errors.isEmpty else {
            throw ValidationError("Finalization failed: \(errors)")
        }
        print("Finalized:", psbt.isFinalized)

        let transaction = try psbt.extractTransaction()
        print("Transaction txid:", transaction.id)
        print("Witness items:", transaction.ins[0].witness.stack.count)
        print("Serialized:", Base16.encode(transaction.serialized))

        do {
            try transaction.verifyScripts(prevouts: [prevout], config: .standard)
            print("Verification: passed")
        } catch {
            print("Verification: failed (\(error))")
        }
    }
}
