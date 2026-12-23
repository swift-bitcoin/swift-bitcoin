import CSECP256K1
import protocol Crypto.HashFunction

/// A secp256k1 secret key: the private half of a key pair, used to sign.
///
/// Create a random key with ``init()``, or restore one from its 32 bytes with ``init(rawRepresentation:)-(Collection<UInt8>)`` or
/// ``init(hex:)``. Share its ``publicKey``, and sign with ``ecdsaSignature(for:)``,
/// ``schnorrSignature(for:auxiliaryRandomness:)`` or ``recoverableSignature(for:compressedPublicKey:)``.
///
/// ```swift
/// let secretKey = SecretKey()
/// let signature = secretKey.schnorrSignature(for: "Hello, Bitcoin!".utf8)
/// secretKey.publicKey.isValidSignature(signature, for: "Hello, Bitcoin!".utf8) // true
/// ```
///
/// A secret key's ``description`` doesn't reveal the key, so printing or logging one doesn't leak it. Export it
/// explicitly with ``rawRepresentation``.
public struct SecretKey: Hashable, Sendable, CustomStringConvertible {
    /// Creates a random secret key.
    ///
    /// The bytes come from the system's cryptographically secure random number generator.
    public init() {
        var bytes: [UInt8]
        repeat {
            bytes = getRandomBytes(Self.byteCount)
        } while eccSigningContext.ecSeckeyVerify(bytes.span) == 0
        self.data = bytes
    }

    /// Creates a secret key from its 32-byte big-endian representation.
    ///
    /// - Parameter rawRepresentation: The key as a 32-byte big-endian number.
    /// - Returns: `nil` unless `rawRepresentation` is 32 bytes and, as a number, from 1 to the curve order minus 1.
    public init?(rawRepresentation: some Collection<UInt8>) {
        self.init(Array(rawRepresentation).span)
    }

    /// Creates a secret key from the 64 hexadecimal digits of its ``rawRepresentation``, in either case.
    ///
    /// - Returns: `nil` unless `hex` is hexadecimal and its bytes are a valid key, as for
    ///   ``init(rawRepresentation:)-(Collection<UInt8>)``.
    public init?(hex: String) {
        guard let data = [UInt8](hex: hex) else {
            return nil
        }
        self.init(data.span)
    }

    package init?(_ data: [UInt8]) {
        self.init(data.span)
    }

    package init?(_ data: Span<UInt8>) {
        guard data.count == Self.byteCount, eccSigningContext.ecSeckeyVerify(data) != 0 else {
            return nil
        }
        self.data = [UInt8](data.bytes)
    }

    /// The key's 32 bytes.
    package let data: [UInt8]

    /// The key as a 32-byte big-endian number.
    ///
    /// Anyone with these bytes can sign as this key: keep them secret.
    public var rawRepresentation: [UInt8] { data }

    /// A description that doesn't reveal the key.
    public var description: String { "SecretKey(redacted)" }

    /// The public key of this secret key, in compressed form.
    public var publicKey: PublicKey { .init(self) }

    /// The public key of this secret key with an even Y coordinate, as BIP340 identifies keys by their X
    /// coordinate alone.
    ///
    /// It's ``publicKey``, negated when its Y coordinate is odd. Its ``PublicKey/xOnlyRepresentation`` is the
    /// 32-byte x-only key that Schnorr signatures and taproot use.
    public var xOnlyPublicKey: PublicKey { .init(self, requireEvenY: true) }

    // MARK: - ECDSA

    /// Signs a message with ECDSA, hashing it with ``SHA256d`` first.
    ///
    /// Signing is deterministic (RFC 6979) and produces a low R and a low S value, as Bitcoin Core does. To sign a
    /// text message so that anyone can recover the public key, as wallets' "sign message" feature does, use
    /// ``recoverableSignature(for:compressedPublicKey:)``.
    ///
    /// - Parameter message: The bytes to sign, such as `"text".utf8`.
    /// - Returns: The signature, which ``PublicKey/isValidSignature(_:for:)-(ECDSASignature,_)`` verifies.
    public func ecdsaSignature(for message: some Collection<UInt8>) -> ECDSASignature {
        ecdsaSignature(forHash: messageHash(message).span)
    }

    /// Signs a 32-byte hash, such as a transaction's signature hash, with ECDSA.
    ///
    /// - Parameter hash: The 32 bytes to sign.
    /// - Precondition: `hash` is 32 bytes.
    public func ecdsaSignature(forHash hash: some Collection<UInt8>) -> ECDSASignature {
        ecdsaSignature(forHash: Array(hash).span)
    }

    package func ecdsaSignature(forHash hash: Span<UInt8>) -> ECDSASignature {
        ECDSASignature(hash: hash, secretKey: self)
    }

    // MARK: - Schnorr

    /// Signs a message with a BIP340 Schnorr signature, hashing it with ``SHA256d`` first.
    ///
    /// The signature is valid for this key's x-only public key, ``xOnlyPublicKey``.
    ///
    /// - Parameters:
    ///   - message: The bytes to sign, such as `"text".utf8`.
    ///   - auxiliaryRandomness: 32 bytes of fresh randomness to mix into the nonce, as BIP340 recommends; `nil`
    ///     signs deterministically.
    /// - Precondition: `auxiliaryRandomness`, when given, is 32 bytes.
    public func schnorrSignature(
        for message: some Collection<UInt8>, auxiliaryRandomness: [UInt8]? = nil
    ) -> SchnorrSignature {
        schnorrSignature(forHash: messageHash(message).span, auxiliaryRandomness: auxiliaryRandomness)
    }

    /// Signs a 32-byte hash, such as a taproot signature hash, with a BIP340 Schnorr signature.
    ///
    /// - Parameters:
    ///   - hash: The 32 bytes to sign.
    ///   - auxiliaryRandomness: 32 bytes of fresh randomness to mix into the nonce, as BIP340 recommends; `nil`
    ///     signs deterministically.
    /// - Precondition: `hash` is 32 bytes, and so is `auxiliaryRandomness` when given.
    public func schnorrSignature(
        forHash hash: some Collection<UInt8>, auxiliaryRandomness: [UInt8]? = nil
    ) -> SchnorrSignature {
        schnorrSignature(forHash: Array(hash).span, auxiliaryRandomness: auxiliaryRandomness)
    }

    package func schnorrSignature(forHash hash: Span<UInt8>, auxiliaryRandomness: [UInt8]? = nil) -> SchnorrSignature {
        SchnorrSignature(hash: hash, secretKey: self, auxiliaryRandomness: auxiliaryRandomness)
    }

    // MARK: - Recoverable

    /// Signs a message in Bitcoin's signed-message format, from which the signer's public key can be recovered.
    ///
    /// The message is prefixed with `"\u{18}Bitcoin Signed Message:\n"` and its length, then hashed with
    /// ``SHA256d``, so the signature can't double as a transaction signature. This is the format of Bitcoin Core's
    /// `signmessage`, which shows it as ``RecoverableSignature/base64EncodedString()``.
    ///
    /// - Parameters:
    ///   - message: The message's bytes, such as `"text".utf8`.
    ///   - compressedPublicKey: Whether the key recovered from the signature is in compressed form. Wallets use
    ///     compressed keys; legacy uncompressed-key addresses need `false`.
    public func recoverableSignature(
        for message: some Collection<UInt8>, compressedPublicKey: Bool = true
    ) -> RecoverableSignature {
        recoverableSignature(
            forHash: RecoverableSignature.messageHash(message).span, compressedPublicKey: compressedPublicKey)
    }

    /// Signs a 32-byte hash with a recoverable ECDSA signature.
    ///
    /// - Parameters:
    ///   - hash: The 32 bytes to sign.
    ///   - compressedPublicKey: Whether the key recovered from the signature is in compressed form.
    /// - Precondition: `hash` is 32 bytes.
    public func recoverableSignature(
        forHash hash: some Collection<UInt8>, compressedPublicKey: Bool = true
    ) -> RecoverableSignature {
        recoverableSignature(forHash: Array(hash).span, compressedPublicKey: compressedPublicKey)
    }

    package func recoverableSignature(forHash hash: Span<UInt8>, compressedPublicKey: Bool = true) -> RecoverableSignature {
        RecoverableSignature(hash: hash, secretKey: self, compressedPublicKey: compressedPublicKey)
    }

    // MARK: - Tweaking

    /// Adds a 32-byte tweak to this key, modulo the curve order, as BIP32 derives child keys.
    ///
    /// The result's public key is this key's ``publicKey`` tweaked by the same value
    /// (``PublicKey/tweaked(by:)-(Collection<UInt8>)``).
    ///
    /// - Parameter tweak: A 32-byte big-endian number.
    /// - Returns: `nil` unless `tweak` is 32 bytes, below the curve order, and doesn't make the key zero. BIP32 skips
    ///   to the next index when this happens.
    public func tweaked(by tweak: some Collection<UInt8>) -> SecretKey? {
        tweaked(by: Array(tweak).span)
    }

    package func tweaked(by tweak: Span<UInt8>) -> SecretKey? {
        guard tweak.count == 32 else { return nil }
        var secretKeyBytes = data
        var secretKeyBytesSpan = secretKeyBytes.mutableSpan
        guard eccSigningContext.ecSeckeyTweakAdd(seckey: &secretKeyBytesSpan, tweak32: tweak) != 0 else {
            return nil
        }
        return Self(secretKeyBytes.span)
    }

    /// Tweaks this key as BIP341 tweaks a taproot internal key: negates it if its public key has an odd Y
    /// coordinate, then adds `tweak`.
    ///
    /// The result signs for this key's ``xOnlyPublicKey`` tweaked by the same value
    /// (``PublicKey/xOnlyTweaked(by:)-(Collection<UInt8>)``), which is how a taproot output's key is spent by its key path.
    ///
    /// - Parameter tweak: A 32-byte big-endian number, normally a `TapTweak` tagged hash.
    /// - Returns: `nil` unless `tweak` is 32 bytes, below the curve order, and doesn't make the key zero. For a
    ///   tagged hash the chance is negligible.
    public func xOnlyTweaked(by tweak: some Collection<UInt8>) -> SecretKey? {
        xOnlyTweaked(by: Array(tweak).span)
    }

    package func xOnlyTweaked(by tweak: Span<UInt8>) -> SecretKey? {
        guard tweak.count == 32 else { return nil }
        var keypair = CollectionOfOne(Keypair())
        var keypairSpan = keypair.mutableSpan
        guard eccSigningContext.keypairCreate(keypair: &keypairSpan, seckey: data.span) != 0 else {
            preconditionFailure()
        }
        guard SECP256K1Context.shared.keypairXOnlyTweakAdd(keypair: &keypairSpan, tweak32: tweak) != 0 else {
            return nil
        }
        var tweakedSecretKey = [UInt8](repeating: 0, count: Self.byteCount)
        var tweakedSecretKeySpan = tweakedSecretKey.mutableSpan
        guard SECP256K1Context.shared.keypairSec(seckey: &tweakedSecretKeySpan, keypair: keypair.span) != 0 else {
            preconditionFailure()
        }
        return Self(tweakedSecretKey.span)
    }

    /// The length of a secret key, in bytes.
    package static let byteCount = 32
}

/// The ``SHA256d`` hash that ECDSA and Schnorr message signing sign.
func messageHash(_ message: some Collection<UInt8>) -> [UInt8] {
    let bytes = Array(message)
    return Array(SHA256d.hash(bytes: bytes.span.bytes))
}
