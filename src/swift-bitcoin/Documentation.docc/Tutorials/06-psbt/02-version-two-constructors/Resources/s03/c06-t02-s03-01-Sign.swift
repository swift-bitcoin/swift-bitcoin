import ArgumentParser
import BitcoinBase
import BitcoinPSBT
import BitcoinWallet
import Foundation

struct Sign: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Sign a party's inputs with its master key, by the origins in the PSBT.")

    @Argument(help: "The base64 PSBT file to sign.")
    var inputFile: String

    @Argument(help: "The file to write the signed base64 PSBT to.")
    var outputFile: String

    @Option(help: "The signing party: alice or bob.")
    var party: Party = .alice

    enum Party: String, CaseIterable, ExpressibleByArgument {
        case alice, bob

        var master: ExtendedKey {
            switch self {
            case .alice: Parties.aliceMaster
            case .bob: Parties.bobMaster
            }
        }
    }

    func run() throws {
        let base64 = try String(contentsOfFile: inputFile, encoding: .utf8)
        var psbt = try PartiallySignedTransaction(base64: base64)

        // One call signs every input whose key descends from the master key —
        // the signer finds them by the origins the constructors filled in.
        let signed = try psbt.sign(using: party.master)
        print("Signed by \(party.rawValue): inputs \(signed)")

        try psbt.base64.write(toFile: outputFile, atomically: true, encoding: .utf8)
        print("Wrote \(outputFile)")
    }
}
