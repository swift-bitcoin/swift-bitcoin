import CSECP256K1
import Crypto

/// A BIP340 Schnorr signature on the secp256k1 curve, as taproot transactions use.
///
/// Create one by signing with ``SecretKey/schnorrSignature(for:auxiliaryRandomness:)`` or
/// ``SecretKey/schnorrSignature(forHash:auxiliaryRandomness:)-(Collection<UInt8>,_)``, or parse one with ``init(rawRepresentation:)-(Collection<UInt8>)``.
/// Verify it with ``PublicKey/isValidSignature(_:for:)-(SchnorrSignature,_)``.
///
/// A Schnorr signature is valid for an x-only public key: the X coordinate of the signer's key, with the Y
/// coordinate taken to be even (``SecretKey/xOnlyPublicKey``).
public struct SchnorrSignature: Equatable, Sendable, CustomStringConvertible {
    /// Creates a signature from its 64 bytes: the X coordinate of R, then S.
    ///
    /// Whether the bytes are a valid signature is only known when verifying it.
    ///
    /// - Returns: `nil` unless `rawRepresentation` is 64 bytes.
    public init?(rawRepresentation: some Collection<UInt8>) {
        self.init(Array(rawRepresentation).span)
    }

    /// Creates a signature from the 128 hexadecimal digits of its ``rawRepresentation``, in either case.
    ///
    /// - Returns: `nil` unless `hex` is 64 bytes in hexadecimal.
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
        guard data.count == Self.byteCount else {
            return nil
        }
        self.data = [UInt8](data.bytes)
    }

    /// Signs `hash`, which must be 32 bytes, as must `auxiliaryRandomness` when given.
    package init(hash: Span<UInt8>, secretKey: SecretKey, auxiliaryRandomness: [UInt8]? = nil) {
        precondition(hash.count == Self.hashLength, "A Schnorr signature hash must be 32 bytes")
        precondition(auxiliaryRandomness.map { $0.count == 32 } ?? true, "Auxiliary randomness must be 32 bytes")
        data = signSchnorr(hash: hash, secretKey: secretKey, auxiliaryRandomness: auxiliaryRandomness)
        assert(data.count == Self.byteCount)
    }

    /// The signature's 64 bytes.
    package let data: [UInt8]

    /// The signature's 64 bytes: the X coordinate of R, then S.
    public var rawRepresentation: [UInt8] { data }

    /// The hexadecimal digits of ``rawRepresentation``.
    public var description: String {
        data.hex
    }

    /// The signature in Base64, as some tools display signatures.
    package var base64: String {
        Base64.encode(data)
    }

    /// Whether this is a valid BIP340 signature of `hash` by `publicKey`'s x-only key; `false` for a hash that isn't
    /// 32 bytes.
    package func verify(hash: Span<UInt8>, publicKey: PublicKey) -> Bool {
        guard hash.count == Self.hashLength else { return false }
        return verifySchnorr(sigData: data.span, hash: hash, pubkey: publicKey)
    }

    /// The length of a hash that a Schnorr signature signs here, in bytes.
    static let hashLength = SHA256d.Digest.byteCount

    /// The length of a signature, in bytes.
    package static let byteCount = 64
}

/// Requires global signing context to be initialized.
private func signSchnorr(hash: Span<UInt8>, secretKey: SecretKey, auxiliaryRandomness: [UInt8]?) -> [UInt8] {
    precondition(hash.count == SchnorrSignature.hashLength)

    var keypair = CollectionOfOne(Keypair())
    var keypairSpan = keypair.mutableSpan
    guard eccSigningContext.keypairCreate(keypair: &keypairSpan, seckey: secretKey.data.span) != 0 else {
        preconditionFailure()
    }

    // Do the signing.
    var sigOut = [UInt8](repeating: 0, count: 64)
    var sigOutSpan = sigOut.mutableSpan
    guard
        eccSigningContext.schnorrsigSign32(
            sig64: &sigOutSpan, msg32: hash, keypair: keypair.span, auxRand32: auxiliaryRandomness?.span) != 0
    else {
        preconditionFailure()
    }

    // Additional verification step to prevent using a potentially corrupted signature.
    // This public key will be tweaked if a tweak was added to the keypair earlier.
    var xonlyPubkey = CollectionOfOne(XOnlyPubkey())
    var xonlyPubkeySpan = xonlyPubkey.mutableSpan
    var paritySpan = MutableSpan<Int32>?.none
    guard
        SECP256K1Context.shared.keypairXOnlyPub(pubkey: &xonlyPubkeySpan, pkParity: &paritySpan, keypair: keypair.span)
            != 0
    else {
        preconditionFailure()
    }

    guard SECP256K1Context.shared.schnorrsigVerify(sig64: sigOut.span, msg: hash, pubkey: xonlyPubkey.span) != 0
    else {
        preconditionFailure()
    }

    return sigOut
}

private func verifySchnorr(sigData: Span<UInt8>, hash: Span<UInt8>, pubkey: PublicKey) -> Bool {
    precondition(sigData.count == SchnorrSignature.byteCount)
    precondition(hash.count == SchnorrSignature.hashLength)
    // guard !pubkeyData.isEmpty else { return false }

    // The X coordinate, bytes 1 to 32 of both the compressed and the uncompressed encoding.
    let parsed = pubkey.withXOnlySpan { input32 in
        var xonlyPubkey = CollectionOfOne(XOnlyPubkey())
        var xonlyPubkeySpan = xonlyPubkey.mutableSpan
        let result = SECP256K1Context.shared.xonlyPubkeyParse(pubkey: &xonlyPubkeySpan, input32: input32)
        return result != 0 ? xonlyPubkey : nil
    }
    guard let xonlyPubkey = parsed else {
        return false
    }
    return SECP256K1Context.shared.schnorrsigVerify(sig64: sigData, msg: hash, pubkey: xonlyPubkey.span) != 0
}
