import BitcoinCrypto

/// Fixed demo secret keys so every run produces identical scripts and signatures.
enum DemoKeys {
    /// Secret key `1`: 31 zero bytes followed by a `1` byte.
    static let alice = SecretKey(rawRepresentation: [UInt8](repeating: 0, count: 31) + [1])!
    /// Secret key `2`.
    static let bob = SecretKey(rawRepresentation: [UInt8](repeating: 0, count: 31) + [2])!
}
