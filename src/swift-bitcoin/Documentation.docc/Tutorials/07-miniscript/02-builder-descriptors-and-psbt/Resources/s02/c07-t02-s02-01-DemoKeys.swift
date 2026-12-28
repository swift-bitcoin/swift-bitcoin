import BitcoinCrypto
import Foundation

/// Fixed demo secret keys so every run produces identical scripts and signatures.
enum DemoKeys {
    /// Secret key `1`: 31 zero bytes followed by a `1` byte.
    static let alice = SecretKey(rawRepresentation: [UInt8](repeating: 0, count: 31) + [1])!
    /// Secret key `2`.
    static let bob = SecretKey(rawRepresentation: [UInt8](repeating: 0, count: 31) + [2])!
    /// Secret key `3`.
    static let carol = SecretKey(rawRepresentation: [UInt8](repeating: 0, count: 31) + [3])!

    /// Compressed public keys in hex, as Miniscript writes them.
    static var aliceHex: String { Base16.encode(alice.publicKey.compressedRepresentation) }
    static var bobHex: String { Base16.encode(bob.publicKey.compressedRepresentation) }
}
