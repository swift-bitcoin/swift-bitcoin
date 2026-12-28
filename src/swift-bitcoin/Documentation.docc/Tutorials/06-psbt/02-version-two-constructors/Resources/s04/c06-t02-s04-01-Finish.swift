import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinPSBT
import BitcoinWallet
import Foundation

struct Finish: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Combine the signed PSBTs, finalize and extract the transaction.")

    @Argument(help: "Alice's signed base64 PSBT file.")
    var aliceFile: String

    @Argument(help: "Bob's signed base64 PSBT file.")
    var bobFile: String

    func run() throws {
        let alice = try PartiallySignedTransaction(base64: try String(contentsOfFile: aliceFile, encoding: .utf8))
        let bob = try PartiallySignedTransaction(base64: try String(contentsOfFile: bobFile, encoding: .utf8))

        var combined = try alice.combined(with: bob)
        print("Combined signatures:", combined.ins.map(\.partialSignatures.count))

        let errors = combined.finalize()
        guard errors.isEmpty else {
            throw ValidationError("Finalization failed for inputs \(errors.keys.sorted()).")
        }
        print("Finalized:", combined.isFinalized)

        let transaction = try combined.extractTransaction()
        print("Transaction txid:", transaction.id)
        print("Witness items per input:", transaction.ins.map(\.witness.stack.count))
        print("Serialized:", Base16.encode(transaction.serialized))

        let prevouts = [try Parties.alice.prevout, try Parties.bob.prevout]
        do {
            try transaction.verifyScripts(prevouts: prevouts, config: .standard)
            print("Verification: passed")
        } catch {
            print("Verification: failed (\(error))")
        }
    }
}
