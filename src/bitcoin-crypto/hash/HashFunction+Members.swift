public import protocol Crypto.HashFunction
public import protocol Foundation.DataProtocol

// `hash(data:)` and `update(data:)` are extension members of swift-crypto's `HashFunction` (CryptoKit's on Apple
// platforms). With `MemberImportVisibility`, a client sees a member only if it imports the module that declares it,
// so a client that imports only BitcoinCrypto can't call swift-crypto's. Declaring them again here, on each concrete
// type, makes `import BitcoinCrypto` enough. They have the same signatures, and a member of the concrete type takes
// precedence over a protocol extension member, so a client that also imports Crypto or CryptoKit sees no ambiguity.
//
// `SHA256` is swift-crypto's type, so it gets none of these. Declaring its members again would break clients: one that
// imports CryptoKit and a module that loads BitcoinCrypto, without importing BitcoinCrypto, would have its own
// `SHA256.hash(data:)` calls resolve to the member here and fail, and redeclared `init()` and `finalize()` would be
// ambiguous for one that imports both. A client hashes with `SHA256` by importing Crypto or CryptoKit.

extension HashFunction {
    /// swift-crypto's `hash(data:)`: in this generic context, the call resolves to the protocol extension.
    fileprivate static func cryptoHash<D: DataProtocol>(data: D) -> Digest { hash(data: data) }

    /// swift-crypto's `update(data:)`, which hands each contiguous region to `update(bufferPointer:)` without copying.
    fileprivate mutating func cryptoUpdate<D: DataProtocol>(data: D) { update(data: data) }
}

extension SHA256d {
    /// Hashes `data` in one call.
    public static func hash<D: DataProtocol>(data: D) -> Digest { cryptoHash(data: data) }

    /// Absorbs `data` into the hash. Call it as many times as needed, then ``finalize()``.
    public mutating func update<D: DataProtocol>(data: D) { cryptoUpdate(data: data) }
}

extension Hash160 {
    /// Hashes `data` in one call.
    public static func hash<D: DataProtocol>(data: D) -> Digest { cryptoHash(data: data) }

    /// Absorbs `data` into the hash. Call it as many times as needed, then ``finalize()``.
    public mutating func update<D: DataProtocol>(data: D) { cryptoUpdate(data: data) }
}

extension RIPEMD160 {
    /// Hashes `data` in one call.
    public static func hash<D: DataProtocol>(data: D) -> Digest { cryptoHash(data: data) }

    /// Absorbs `data` into the hash. Call it as many times as needed, then ``finalize()``.
    public mutating func update<D: DataProtocol>(data: D) { cryptoUpdate(data: data) }
}
