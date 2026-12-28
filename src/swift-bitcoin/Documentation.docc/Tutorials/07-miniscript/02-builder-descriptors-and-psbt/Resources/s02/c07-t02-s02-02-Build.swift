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
    }
}
