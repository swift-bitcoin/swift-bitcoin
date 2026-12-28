import ArgumentParser
import BitcoinBase
import BitcoinPSBT
import BitcoinWallet
import Foundation

struct Show: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Inspect a PSBT file's inputs, outputs and signatures.")

    @Argument(help: "The base64 PSBT file to inspect.")
    var inputFile: String

    func run() throws {
        let base64 = try String(contentsOfFile: inputFile, encoding: .utf8)
        let psbt = try PartiallySignedTransaction(base64: base64)

        print("PSBT version:", psbt.version.rawValue)
        print("Inputs:", psbt.ins.count, "Outputs:", psbt.outs.count)
        print("Unsigned txid:", try psbt.unsignedTransaction.id)
        print("Fee:", try psbt.fee.satoshis, "sats")
        print("Finalized:", psbt.isFinalized)

        let input = psbt[input: 0]
        print("Witness prevout script:", input.witnessPreviousOutput?.script.asm() ?? "missing")
        print("Witness script:", input.witnessScript?.asm() ?? "missing")
        print("Derivation paths:", input.derivationPaths.count)
        print("Partial signatures:", input.partialSignatures.count)
        print("Final script witness items:", input.finalScriptWitness?.stack.count ?? 0)
    }
}
