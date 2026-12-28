import BitcoinCrypto
import BitcoinMiniscript

extension PublicKey {
    var hex: String { Base16.encode(compressedRepresentation) }
}

/// The demo spending policy: Alice any time, or Bob after 144 blocks.
enum Workflow {
    /// The policy, with the demo keys' hex in it: `or(99@pk(…),1@and(pk(…),older(144)))`.
    static var policy: Policy {
        get throws {
            try Policy(
                "or(99@pk(\(DemoKeys.alice.publicKey.hex)),"
                    + "1@and(pk(\(DemoKeys.bob.publicKey.hex)),older(144)))")
        }
    }

    /// The policy compiled to Miniscript.
    static var miniscript: Miniscript {
        get throws {
            try policy.compile()
        }
    }
}
