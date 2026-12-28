import ArgumentParser
import BitcoinMiniscript
import Foundation

struct Analyze: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Analyze a Miniscript expression and lift it to a semantic policy.")

    @Argument(help: "The Miniscript, such as or_d(pk(<hex>),older(144)). Defaults to the compiled demo policy.")
    var miniscript: String?

    func run() throws {
        let source = try miniscript ?? Workflow.miniscript.description
        let miniscript = try Miniscript(source)
        print("Miniscript:", miniscript.description)
        print(miniscript.analysis)
        let lifted = try miniscript.lifted()
        print("Lifted policy:", lifted.description)
        print("Minimum keys:", lifted.minimumKeys ?? "none")
        print("Relative timelocks:", lifted.relativeTimelocks)
    }
}
