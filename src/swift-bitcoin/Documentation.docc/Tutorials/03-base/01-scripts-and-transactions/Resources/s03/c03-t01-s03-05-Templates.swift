import ArgumentParser
import BitcoinBase
import BitcoinCrypto

struct Templates: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Build standard output scripts and recognize their templates."
    )

    func run() {
        let alice = DemoKeys.alice.publicKey
        let bob = DemoKeys.bob.publicKey
        let carol = DemoKeys.carol.publicKey

        let multisig = Script.payToMultisig(2, of: [alice, bob, carol])!
        let examples: [(name: String, script: Script)] = [
            ("Pay to public key hash (P2PKH)", .payToPubkeyHash(alice)),
            ("Pay to witness public key hash (P2WPKH)", .payToWitnessPubkeyHash(alice)),
            ("Pay to taproot (P2TR)", .payToTaproot(internalKey: alice)),
            ("Data carrier (OP_RETURN)", .dataCarrier("Swift Bitcoin")),
            ("Bare 2-of-3 multisig", multisig),
            ("Pay to script hash (P2SH wrapping multisig)", .payToScriptHash(multisig)),
            ("Pay to witness script hash (P2WSH wrapping multisig)", .payToWitnessScriptHash(multisig)),
        ]
        for example in examples {
            print("=== \(example.name) ===")
            print("Assembly: \(example.script.asm())")
            print("Hex: \(Base16.encode(example.script.serialized))")
            print("Template: \(describe(example.script.outputTemplate))")
        }
    }

    private func describe(_ template: OutputTemplate) -> String {
        switch template {
        case .payToPubkey(let key):
            return "payToPubkey (\(key.count) key bytes)"
        case .payToPubkeyHash(let hash):
            return "payToPubkeyHash (\(hash.count) hash bytes)"
        case .payToScriptHash(let hash):
            return "payToScriptHash (\(hash.count) hash bytes)"
        case .payToMultisig(let threshold, let keys):
            return "payToMultisig (\(threshold) of \(keys.count))"
        case .nullData:
            return "nullData"
        case .payToAnchor:
            return "payToAnchor"
        case .payToWitnessPubkeyHash(let hash):
            return "payToWitnessPubkeyHash (\(hash.count) hash bytes)"
        case .payToWitnessScriptHash(let hash):
            return "payToWitnessScriptHash (\(hash.count) hash bytes)"
        case .payToTaproot(let outputKey):
            return "payToTaproot (output key \(Base16.encode(outputKey)))"
        case .witnessUnknown(let version, let program):
            return "witnessUnknown (version \(version), \(program.count) bytes)"
        case .nonStandard:
            return "nonStandard"
        }
    }
}
