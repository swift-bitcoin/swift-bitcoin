import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinPSBT
import BitcoinWallet
import Foundation

struct Combine: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Combine two signed PSBTs, finalize and extract the transaction.")

    @Argument(help: "The first signed base64 PSBT file.")
    var firstFile: String

    @Argument(help: "The second signed base64 PSBT file.")
    var secondFile: String

    func run() throws {
        let first = try PartiallySignedTransaction(base64: try String(contentsOfFile: firstFile, encoding: .utf8))
        let second = try PartiallySignedTransaction(base64: try String(contentsOfFile: secondFile, encoding: .utf8))

        var combined = try first.combined(with: second)
        print("Combined partial signatures:", combined[input: 0].partialSignatures.count)

        let errors = combined.finalize()
        guard errors.isEmpty else {
            throw ValidationError("Finalization failed for inputs \(errors.keys.sorted()).")
        }
        print("Finalized:", combined.isFinalized)

        let transaction = try combined.extractTransaction()
        print("Transaction txid:", transaction.id)
    }
}
