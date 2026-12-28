import BitcoinBase
import BitcoinCrypto
import BitcoinPSBT
import BitcoinWallet
import Foundation

/// The deterministic funding transaction the workflow spends: a 2-of-2 P2WSH output paying Alice and Bob.
enum Workflow {
    static let witnessScript: Script = {
        guard let script = Script.payToMultisig(2, of: [DemoKeys.alice.publicKey, DemoKeys.bob.publicKey]) else {
            fatalError("Could not build the multisig script.")
        }
        return script
    }()

    static let funding = Transaction(
        version: .v1,
        ins: [.init(outpoint: .coinbase)],
        outs: [.init(value: 100_000, script: .payToWitnessScriptHash(witnessScript))])

    static let unsigned = Transaction(
        version: .v2,
        ins: [.init(outpoint: funding.outpoint(0))],
        outs: [.init(value: 99_000, script: .payToWitnessPubkeyHash(DemoKeys.carol.publicKey))])

    /// The origins of the two signers' keys, as hardware wallets identify them.
    static func origins() -> [PublicKey: DerivationPath] {
        [
            DemoKeys.alice.publicKey: DerivationPath(fingerprint: Fingerprint("3442193e")!, steps: [0, 0]),
            DemoKeys.bob.publicKey: DerivationPath(fingerprint: Fingerprint("b0b0b0b0")!, steps: [1, 0]),
        ]
    }
}
