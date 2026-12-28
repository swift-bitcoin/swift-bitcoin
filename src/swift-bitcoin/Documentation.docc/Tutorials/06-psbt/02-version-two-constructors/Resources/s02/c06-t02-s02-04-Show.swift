import ArgumentParser
import BitcoinBase
import BitcoinPSBT
import BitcoinWallet
import Foundation

struct Show: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Inspect a version 2 PSBT file.")

    @Argument(help: "The base64 PSBT file to inspect.")
    var inputFile: String

    func run() throws {
        let base64 = try String(contentsOfFile: inputFile, encoding: .utf8)
        let psbt = try PartiallySignedTransaction(base64: base64)

        print("PSBT version:", psbt.version.rawValue)
        print("Inputs:", psbt.ins.count, "Outputs:", psbt.outs.count)
        print("Unique ID:", try psbt.uniqueID)
        print("Fee:", try psbt.fee.satoshis, "sats")
        print("Finalized:", psbt.isFinalized)

        for (i, input) in psbt.ins.enumerated() {
            print("Input \(i):", input.outpoint.txID, "derivation paths:", input.derivationPaths.count)
        }
        for (i, output) in psbt.outs.enumerated() {
            print("Output \(i):", output.value.satoshis, "sats")
        }
    }
}
