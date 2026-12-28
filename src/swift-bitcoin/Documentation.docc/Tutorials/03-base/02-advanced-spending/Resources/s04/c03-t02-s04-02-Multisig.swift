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

        // Alice and Carol sign, in script key order; Bob's slot stays empty.
        let signers = [DemoKeys.alice, DemoKeys.carol]
        let signatures: [[UInt8]]
        switch type {
        case .bare, .p2sh:
            signatures = try signers.map {
                try Workflow.ecdsa(tx, key: $0, scriptCode: multisigScript)
            }
        case .p2wsh:
            signatures = try signers.map {
                try Workflow.ecdsaSegwit(tx, key: $0, scriptCode: multisigScript, prevout: prevout)
            }
        }

        // OP_CHECKMULTISIG pops one extra item: the dummy. Bare and P2SH spend
        // through the scriptSig; P2WSH through the witness, revealing the script.
        let dummy: Script.Operation = .zero
        switch type {
        case .bare:
            tx.ins[0].script = .init([dummy] + signatures.map { .pushBytes($0) })
        case .p2sh:
            tx.ins[0].script = .init([dummy] + signatures.map { .pushBytes($0) } + [.encodeMinimally(multisigScript.serialized)])
        case .p2wsh:
            tx.ins[0].witness = .init([[]] + signatures + [multisigScript.serialized])
        }

        print("Signatures:", signatures.count)
        print("ScriptSig:", tx.ins[0].script.asm())
        print("Witness items:", tx.ins[0].witness.stack.count)
        print("Signed txid:", tx.id)
        Workflow.verify(tx, prevout: prevout)
    }
}
