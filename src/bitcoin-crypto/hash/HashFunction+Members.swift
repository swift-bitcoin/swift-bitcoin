public import protocol Crypto.HashFunction

// `hash(data:)` and `update(data:)` are extension members of swift-crypto's `HashFunction` (CryptoKit's on Apple
// platforms). With `MemberImportVisibility`, a client sees a member only if it imports the module that declares it,
// so without these, a client that imports only BitcoinCrypto couldn't hash with BitcoinCrypto's own types. A member of
// the concrete type takes precedence over a protocol extension member, so a client that also imports Crypto or
// CryptoKit sees no ambiguity.
//
// `SHA256` is swift-crypto's type, so it gets none of these: declaring its members again would break clients that
// import CryptoKit. BitcoinCrypto complements swift-crypto, and a client hashes with `SHA256` by importing it.

extension HashFunction {
    /// Absorbs `data` through swift-crypto's `update(bytes:)`. An array is passed without copying.
    fileprivate mutating func absorb(_ data: some Collection<UInt8>) {
        update(bytes: Array(data).span.bytes)
    }

    fileprivate static func digest(of data: some Collection<UInt8>) -> Digest {
        var hasher = Self()
        hasher.absorb(data)
        return hasher.finalize()
    }
}

extension SHA256d {
    /// Hashes `data` in one call.
    public static func hash(data: some Collection<UInt8>) -> Digest { digest(of: data) }

    /// Absorbs `data` into the hash. Call it as many times as needed, then ``finalize()``.
    public mutating func update(data: some Collection<UInt8>) { absorb(data) }
}

extension Hash160 {
    /// Hashes `data` in one call.
    public static func hash(data: some Collection<UInt8>) -> Digest { digest(of: data) }

    /// Absorbs `data` into the hash. Call it as many times as needed, then ``finalize()``.
    public mutating func update(data: some Collection<UInt8>) { absorb(data) }
}

extension RIPEMD160 {
    /// Hashes `data` in one call.
    public static func hash(data: some Collection<UInt8>) -> Digest { digest(of: data) }

    /// Absorbs `data` into the hash. Call it as many times as needed, then ``finalize()``.
    public mutating func update(data: some Collection<UInt8>) { absorb(data) }
}
