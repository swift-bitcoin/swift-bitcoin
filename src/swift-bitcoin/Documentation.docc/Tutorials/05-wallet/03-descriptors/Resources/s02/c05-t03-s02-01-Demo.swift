import BitcoinCrypto
import BitcoinWallet
import Foundation

/// The demo descriptors, built from one deterministic master key.
enum Demo {
    /// A fixed master key: seed of 32 bytes of `3`, as in the Miniscript tutorial.
    static let master = try! ExtendedKey(seed: [UInt8](repeating: 3, count: 32))

    /// The BIP84 account `m/84h/0h`, native SegWit.
    static var account84: ExtendedKey {
        get throws { try master.derived(at: 84, hardened: true).derived(at: 0, hardened: true) }
    }

    /// The BIP86 account `m/86h/0h`, Taproot.
    static var account86: ExtendedKey {
        get throws { try master.derived(at: 86, hardened: true).derived(at: 0, hardened: true) }
    }

    /// The receiving-and-change descriptor in private form: one descriptor for both chains (BIP389).
    static var wpkhPrivate: String {
        get throws { "wpkh([3442193e/84h/0h]\(try account84.serialized)/<0;1>/*)" }
    }

    /// The same descriptor in public form: an xpub, for watch-only wallets.
    static var wpkhPublic: String {
        get throws { "wpkh([3442193e/84h/0h]\(try account84.neutered.serialized)/<0;1>/*)" }
    }

    /// The Taproot receiving descriptor in private form.
    static var trPrivate: String {
        get throws { "tr([3442193e/86h/0h]\(try account86.serialized)/0/*)" }
    }
}
