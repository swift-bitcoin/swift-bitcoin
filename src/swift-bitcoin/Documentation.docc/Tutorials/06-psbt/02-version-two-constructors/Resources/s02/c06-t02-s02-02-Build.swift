import ArgumentParser
import BitcoinBase
import BitcoinPSBT
import BitcoinWallet
import Foundation

struct Build: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Construct the shared version 2 PSBT, each party appending its input and output.")

    @Argument(help: "The file to write the base64 PSBT to.")
    var outputFile: String

    func run() throws {
        let alice = try Parties.alice
        let bob = try Parties.bob

        // A version 2 PSBT that lets constructors add inputs and outputs (BIP370).
        var psbt = try PartiallySignedTransaction(modifiable: [.inputs, .outputs])
        print("PSBT version:", psbt.version.rawValue)

        // Alice's input: her funding output, and the origin of the key that spends it.
        try psbt.appendInput(.init(
            outpoint: alice.transaction.outpoint(0),
            witnessPreviousOutput: alice.prevout))
        psbt[input: 0].derivationPaths[alice.key.publicKey] = DerivationPath(
            fingerprint: alice.master.fingerprint, steps: [.hardened(84), .hardened(0), 0, 0])
        try psbt.appendOutput(.init(value: 97_500, script: Parties.carolOutput.script))
        print("After Alice: inputs \(psbt.ins.count), outputs \(psbt.outs.count)")

        // Bob's input and output, on the same PSBT.
        try psbt.appendInput(.init(
            outpoint: bob.transaction.outpoint(0),
            witnessPreviousOutput: bob.prevout))
        psbt[input: 1].derivationPaths[bob.key.publicKey] = DerivationPath(
            fingerprint: bob.master.fingerprint, steps: [.hardened(84), .hardened(0), 0, 0])
        try psbt.appendOutput(.init(value: 97_500, script: Parties.carolOutput.script))
        print("After Bob: inputs \(psbt.ins.count), outputs \(psbt.outs.count)")

        // Nothing more may be added: the transaction is what it is.
        try psbt.disallowModifying([.inputs, .outputs])
        print("Modifiable after disallowModifying:", psbt.modifiable!.isEmpty)
        print("Unique ID:", try psbt.uniqueID)
        print("Fee:", try psbt.fee.satoshis, "sats")

        try psbt.base64.write(toFile: outputFile, atomically: true, encoding: .utf8)
        print("Wrote \(outputFile)")
    }
}
