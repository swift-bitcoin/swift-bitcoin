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

    public init(hash: Span<UInt8>, secretKey: SecretKey, additionalEntropy: [UInt8]? = nil) {
        precondition(hash.count == Self.hashLength)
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

    public var base64: String {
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

    public func verify(hash: Span<UInt8>, pubkey: PublicKey) -> Bool {
        assert(hash.count == Self.hashLength)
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

    var xonlyPubkey = CollectionOfOne(XOnlyPubkey())
    var xonlyPubkeySpan = xonlyPubkey.mutableSpan
    guard
        SECP256K1Context.shared.xonlyPubkeyParse(
            pubkey: &xonlyPubkeySpan, input32: pubkey.data.span.extracting(1..<pubkey.data.count)) != 0
    else {
        return false
    }
    return SECP256K1Context.shared.schnorrsigVerify(sig64: sigData, msg: hash, pubkey: xonlyPubkey.span) != 0
}
