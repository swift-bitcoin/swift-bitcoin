import BitcoinCrypto

/// Fixed demo keys so tutorial output is reproducible. Never use them for real funds.
enum DemoKeys {
    static let alice = SecretKey(rawRepresentation: [UInt8](repeating: 0, count: 31) + [1])!
    static let bob = SecretKey(rawRepresentation: [UInt8](repeating: 0, count: 31) + [2])!
    static let carol = SecretKey(rawRepresentation: [UInt8](repeating: 0, count: 31) + [3])!
}
