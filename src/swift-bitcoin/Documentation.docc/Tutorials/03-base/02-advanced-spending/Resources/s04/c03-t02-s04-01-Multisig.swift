import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import Foundation

struct Multisig: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Spend a 2-of-3 multisig output: bare, P2SH or P2WSH.")

    @Option(help: "The wrapper around the multisig script: bare, p2sh or p2wsh.")
    var type: MultisigType = .p2wsh

    enum MultisigType: String, CaseIterable, ExpressibleByArgument {
        case bare, p2sh, p2wsh
    }

    func run() throws {
        // The 2-of-3 multisig script over Alice, Bob and Carol's keys.
        guard let multisigScript = Script.payToMultisig(
            2, of: [DemoKeys.alice.publicKey, DemoKeys.bob.publicKey, DemoKeys.carol.publicKey]
        ) else {
            throw ValidationError("Could not build the multisig script.")
        }
        print("Multisig script:", multisigScript.asm())

        let lockingScript: Script = switch type {
        case .bare: multisigScript
        case .p2sh: .payToScriptHash(multisigScript)
        case .p2wsh: .payToWitnessScriptHash(multisigScript)
        }
        let funding = Workflow.funding(paying: lockingScript)
        let prevout = funding.outs[0]
        print("Funding txid:", funding.id)
        print("Output script:", prevout.script.asm())

        var tx = Workflow.unsigned(spending: funding)

        print("Signatures: (next step)")
    }
}
