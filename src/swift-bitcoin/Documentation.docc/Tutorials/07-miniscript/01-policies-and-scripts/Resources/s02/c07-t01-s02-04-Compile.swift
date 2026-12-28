import ArgumentParser
import BitcoinMiniscript
import BitcoinBase
import Foundation

struct Compile: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Compile a spending policy to Miniscript and to a Bitcoin script.")

    @Argument(help: "The policy, such as or(99@pk(<hex>),1@and(pk(<hex>),older(144))). Defaults to the demo policy.")
    var policy: String?

    func run() throws {
        let source = try policy ?? Workflow.policy.description
        let policy = try Policy(source)
        print("Policy:", policy.description)
        let miniscript = try policy.compile()
        print("Miniscript:", miniscript.description)
        print("Script:", Script(miniscript.compiled).asm())
        print("Sane:", miniscript.isSane)
    }
}
