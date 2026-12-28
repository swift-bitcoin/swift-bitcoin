import BitcoinCrypto
import BitcoinWallet
import Foundation

/// The demo descriptor, built from deterministic extended keys.
enum Workflow {
    /// A fixed master key: seed of 32 bytes of `3`.
    static let master = try! ExtendedKey(seed: [UInt8](repeating: 3, count: 32))

    /// The first account's extended private key: `m/1h`.
    static var account1: String {
        get throws {
            try master.derived(at: 1, hardened: true).serialized
        }
    }

    /// The second account's extended private key: `m/2h`.
    static var account2: String {
        get throws {
            try master.derived(at: 2, hardened: true).serialized
        }
    }

    /// A watch-only-style descriptor of the demo policy, derived at address index 4.
    static var descriptor: Descriptor {
        get throws {
            try Descriptor(
                parsing: "wsh(or_d(pk(\(try account1)/0/*),and_v(v:pkh(\(try account2)/0/*),older(144))))"
            ).derived(at: 4)
        }
    }
}
