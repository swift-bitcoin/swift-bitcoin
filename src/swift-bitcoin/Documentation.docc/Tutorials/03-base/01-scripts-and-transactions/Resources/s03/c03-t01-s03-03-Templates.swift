import ArgumentParser
import BitcoinBase
import BitcoinCrypto

struct Templates: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Build standard output scripts and recognize their templates."
    )

    func run() {
        let alice = DemoKeys.alice.publicKey

        let examples: [(name: String, script: Script)] = [
            ("Pay to public key hash (P2PKH)", .payToPubkeyHash(alice)),
            ("Pay to witness public key hash (P2WPKH)", .payToWitnessPubkeyHash(alice)),
            ("Pay to taproot (P2TR)", .payToTaproot(internalKey: alice)),
            ("Data carrier (OP_RETURN)", .dataCarrier("Swift Bitcoin")),
        ]
        for example in examples {
            print("=== \(example.name) ===")
            print("Assembly: \(example.script.asm())")
            print("Hex: \(Base16.encode(example.script.serialized))")
        }
    }
}
