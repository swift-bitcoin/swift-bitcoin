import CSECP256K1
import Crypto

/// Elliptic curve SECP256K1 signature supporting Schnorr algorithm.
public struct SchnorrSignature: Equatable, Sendable, CustomStringConvertible {
    public init?(message: String, secretKey: SecretKey) {
        self.init(messageData: Array(message.utf8), secretKey: secretKey)
    }

    public init(messageData: Span<UInt8>, secretKey: SecretKey, additionalEntropy: [UInt8]? = nil) {
        self.init(
            hash: getMessageHash(messageData: messageData), secretKey: secretKey,
            additionalEntropy: additionalEntropy)
    }

    public init(messageData: [UInt8], secretKey: SecretKey, additionalEntropy: [UInt8]? = nil) {
        self.init(messageData: messageData.span, secretKey: secretKey, additionalEntropy: additionalEntropy)
    }

    public init(hash: [UInt8], secretKey: SecretKey, additionalEntropy: [UInt8]? = nil) {
        self.init(hash: hash.span, secretKey: secretKey, additionalEntropy: additionalEntropy)
    }

    /// Signs `hash`, which must be 32 bytes, as must `additionalEntropy` when given (BIP340 auxiliary randomness).
    public init(hash: Span<UInt8>, secretKey: SecretKey, additionalEntropy: [UInt8]? = nil) {
        precondition(hash.count == Self.hashLength, "A Schnorr signature hash must be 32 bytes")
        precondition(additionalEntropy.map { $0.count == 32 } ?? true, "Additional entropy must be 32 bytes")
        data = signSchnorr(hash: hash, secretKey: secretKey, additionalEntropy: additionalEntropy)
        assert(data.count == Self.schnorrSignatureLength)
    }

    public init?(_ hex: String) {
        guard let data = [UInt8](hex: hex) else {
            return nil
        }
        self.init(data)
    }

    public init?(_ data: [UInt8]) {
        self.init(data.span)
    }

    public init?(_ data: Span<UInt8>) {
        guard data.count == Self.schnorrSignatureLength else {
            return nil
        }
        self.data = [UInt8](data.bytes)
    }

    public let data: [UInt8]

    public var description: String {
        data.hex
    }

    package var base64: String {
        Base64.encode(data)
    }

    public func verify(message: String, pubkey: PublicKey) -> Bool {
        verify(messageData: Array(message.utf8), pubkey: pubkey)
    }

    public func verify(messageData: Span<UInt8>, pubkey: PublicKey) -> Bool {
        verify(hash: getMessageHash(messageData: messageData).span, pubkey: pubkey)
    }

    public func verify(messageData: [UInt8], pubkey: PublicKey) -> Bool {
        verify(messageData: messageData.span, pubkey: pubkey)
    }

    public func verify(hash: [UInt8], pubkey: PublicKey) -> Bool {
        verify(hash: hash.span, pubkey: pubkey)
    }

    /// Whether this is a valid BIP340 signature of `hash` by `pubkey`'s x-only key; `false` for a hash that isn't 32
    /// bytes.
    public func verify(hash: Span<UInt8>, pubkey: PublicKey) -> Bool {
        guard hash.count == Self.hashLength else { return false }
        return verifySchnorr(sigData: data.span, hash: hash, pubkey: pubkey)
    }

    /// Actually hash256
    static let hashLength = SHA256d.Digest.byteCount

    /// Standard Schnorr signature extended with the sighash type byte.
    public static let schnorrSignatureLength = 64
}

private func getMessageHash(messageData: Span<UInt8>) -> [UInt8] {
    Array(SHA256d.hash(bytes: messageData.bytes))
}

/// Requires global signing context to be initialized.
private func signSchnorr(hash: Span<UInt8>, secretKey: SecretKey, additionalEntropy: [UInt8]?) -> [UInt8] {
    precondition(hash.count == ECDSASignature.hashLength)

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
            sig64: &sigOutSpan, msg32: hash, keypair: keypair.span, auxRand32: additionalEntropy?.span) != 0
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
    precondition(sigData.count == SchnorrSignature.schnorrSignatureLength)
    precondition(hash.count == ECDSASignature.hashLength)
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
