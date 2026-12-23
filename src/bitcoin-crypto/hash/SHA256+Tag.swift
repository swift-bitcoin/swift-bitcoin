public import struct Crypto.SHA256

/// The SHA-256 hash function of swift-crypto, extended with the tagged hashes of BIP340 (`SHA256.Tag`).
///
/// Apart from `SHA256.Tag`, its API is swift-crypto's: to call `SHA256.hash(data:)` or hash in parts, import Crypto, or
/// CryptoKit on Apple platforms. BitcoinCrypto's own hash functions, ``SHA256d``, ``Hash160`` and ``RIPEMD160``,
/// need no other import.
public typealias SHA256 = Crypto.SHA256

extension SHA256 {
    /// A BIP340 tag: `SHA256(tag) || SHA256(tag)` already absorbed into a hasher.
    ///
    /// `SHA256(SHA256(tag) || SHA256(tag) || message)` is the *tagged hash* of BIP340 and BIP341.
    /// The 64-byte prefix depends only on the tag, so a `Tag` computes it once and every hash
    /// starts from a copy of the saved hasher state instead of redoing two compressions.
    ///
    /// Declare the tags a protocol uses as static constants, so each prefix is computed once:
    ///
    /// ```swift
    /// extension SHA256.Tag {
    ///     static let tapLeaf = SHA256.Tag("TapLeaf")
    /// }
    ///
    /// let digest = SHA256.Tag.tapLeaf.hash(data: leafBytes)
    /// ```
    public struct Tag: Sendable {
        private let midstate: SHA256

        /// Creates a tag from its name, such as `TapLeaf` or `BIP0340/challenge`, and computes the prefix.
        public init(_ name: String) {
            let name = Array(name.utf8)
            let nameHash = SHA256.hash(bytes: name.span.bytes).copiedBytes
            var hasher = SHA256()
            hasher.update(bytes: nameHash.span.bytes)
            hasher.update(bytes: nameHash.span.bytes)
            midstate = hasher
        }

        /// A new hasher that has already absorbed the tag prefix, for hashing a message in parts.
        package func makeHasher() -> SHA256 { midstate }

        /// The tagged hash of `data`.
        public func hash(data: some Collection<UInt8>) -> SHA256.Digest {
            hash(bytes: Array(data).span.bytes)
        }

        package func hash(bytes: RawSpan) -> SHA256.Digest {
            var hasher = midstate
            hasher.update(bytes: bytes)
            return hasher.finalize()
        }

        package func hash(bytes: Span<UInt8>) -> SHA256.Digest {
            hash(bytes: bytes.bytes)
        }
    }
}
