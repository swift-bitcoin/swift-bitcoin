import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinPSBT
import BitcoinWallet
import Foundation

struct Sign: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Sign a PSBT file's inputs with one of the demo signers.")

    @Argument(help: "The base64 PSBT file to sign.")
    var inputFile: String

    @Argument(help: "The file to write the signed base64 PSBT to.")
    var outputFile: String

    @Option(help: "The signer: alice or bob.")
    var signer: Signer = .alice

    enum Signer: String, CaseIterable, ExpressibleByArgument {
        case alice, bob

        var secretKey: SecretKey {
            switch self {
            case .alice: DemoKeys.alice
            case .bob: DemoKeys.bob
            }
        }
    }

    func run() throws {
        let base64 = try String(contentsOfFile: inputFile, encoding: .utf8)
        var psbt = try PartiallySignedTransaction(base64: base64)

        try psbt.sign(input: 0, using: signer.secretKey)

        print("Signed by \(signer.rawValue).")
        print("Partial signatures:", psbt[input: 0].partialSignatures.count)
        try psbt.base64.write(toFile: outputFile, atomically: true, encoding: .utf8)
        print("Wrote \(outputFile)")
    }
}
