import ArgumentParser
import BitcoinBase
import BitcoinMiniscript
import BitcoinMiniscriptBuilder
import BitcoinCrypto
import Foundation

struct Build: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Build the demo Miniscript with the Swift DSL and the #miniscript macro.")

    func run() throws {
        // The DSL: wrappers such as `v:` are applied with the ∶ operator (U+2236).
        let expression = P2WSH.miniscript(
            OrD(PK(DemoKeys.alice.publicKey), AndV(V ∶ PKH(DemoKeys.bob.publicKey), Older(144))))
        print("DSL expression:", expression.description)
        print("Script:", Script(expression.compiled).asm())

        // The #miniscript macro type-checks the string at compile time.
        let fromMacro = #miniscript(
            "or_d(pk(\(DemoKeys.alice.publicKey)),and_v(v:pkh(\(DemoKeys.bob.publicKey)),older(144)))")
        print("Macro agrees:", fromMacro.description == expression.description)

        // The parser produces the same script from the expression's text form.
        let parsed = try Miniscript(expression.description)
        print("Parser agrees:", parsed.compiled == expression.compiled)
        print("Sane:", parsed.isSane)
    }
}
