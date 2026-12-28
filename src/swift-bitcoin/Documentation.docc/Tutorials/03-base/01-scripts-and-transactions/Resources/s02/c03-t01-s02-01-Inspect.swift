import ArgumentParser
import BitcoinBase
import BitcoinCrypto

struct Inspect: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Inspect a serialized Bitcoin script."
    )

    @Argument(help: "Script bytes in hexadecimal.")
    var hex: String

    func run() {
        print("Inspecting \(hex)")
    }
}
