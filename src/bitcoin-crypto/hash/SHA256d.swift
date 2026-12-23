public import protocol Crypto.HashFunction
public import struct Crypto.SHA256

/// Bitcoin's `HASH256`: `SHA256(SHA256(message))`.
///
/// Transaction and block identifiers, Base58Check checksums and the messages ``SecretKey`` signs are double
/// SHA-256 hashes. ``SHA256d`` is a `HashFunction`, so it hashes in one call or in parts, like any of swift-crypto's
/// hash functions:
///
/// ```swift
/// let digest = SHA256d.hash(data: bytes)
/// ```
public struct SHA256d: HashFunction, Sendable {
    /// The digest type: an ordinary SHA-256 digest.
    public typealias Digest = SHA256.Digest
    /// The SHA-256 block size, in bytes.
    public static let blockByteCount = SHA256.blockByteCount

    private var sha256 = SHA256()

    /// Creates a hasher.
    public init() {}

    /// Absorbs the bytes `bufferPointer` points to into the first hash.
    @unsafe
    public mutating func update(bufferPointer: UnsafeRawBufferPointer) {
        unsafe sha256.update(bufferPointer: bufferPointer)
    }

    /// Absorbs `bytes` into the first hash.
    public mutating func update(bytes: RawSpan) {
        sha256.update(bytes: bytes)
    }

    /// Returns the double hash of everything absorbed so far.
    public func finalize() -> Digest {
        Self.finishing(sha256)
    }

    /// Completes a double hash: finalizes `firstPass` and hashes the resulting 32 bytes again.
    ///
    /// Use this when the first pass was driven by a plain `SHA256` hasher.
    package static func finishing(_ firstPass: SHA256) -> Digest {
        let inner = firstPass.finalize().copiedBytes
        var outer = SHA256()
        outer.update(bytes: inner.span.bytes)
        return outer.finalize()
    }

    /// Hashes the 64-byte concatenation `left || right` twice, as done for every inner node of a
    /// Bitcoin Merkle tree.
    package static func hash(pairing left: InlineArray<32, UInt8>, _ right: InlineArray<32, UInt8>) -> Digest {
        var first = SHA256()
        first.update(bytes: left.span.bytes)
        first.update(bytes: right.span.bytes)
        return finishing(first)
    }
}
