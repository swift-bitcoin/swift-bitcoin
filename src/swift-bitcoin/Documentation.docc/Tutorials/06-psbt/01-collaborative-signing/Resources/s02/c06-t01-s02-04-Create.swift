import ArgumentParser
import BitcoinBase
import BitcoinPSBT
import BitcoinWallet
import Foundation

struct Create: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Create and update the PSBT, writing it as base64 to a file.")

    @Argument(help: "The file to write the base64 PSBT to.")
    var outputFile: String

    func run() throws {
        var psbt = try PartiallySignedTransaction(Workflow.unsigned)
        psbt[input: 0].witnessPreviousOutput = Workflow.funding.outs[0]
        psbt[input: 0].witnessScript = Workflow.witnessScript
        psbt[input: 0].derivationPaths = Workflow.origins()

        let fee = try psbt.fee
        print("Unsigned txid:", try psbt.unsignedTransaction.id)
        print("Fee:", fee.satoshis, "sats")
        print("PSBT version:", psbt.version.rawValue)
        try psbt.base64.write(toFile: outputFile, atomically: true, encoding: .utf8)
        print("Wrote \(outputFile)")
    }
}
