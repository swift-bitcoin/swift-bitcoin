import CSECP256K1
import Crypto

/// Elliptic curve SECP256K1 signature supporting ECDSA algorithms.
public struct RecoverableSignature: Equatable, Sendable, CustomStringConvertible {
    public init?(message: String, secretKey: SecretKey, recoverCompressedKeys: Bool = true) {
        self.init(messageData: Array(message.utf8), secretKey: secretKey, recoverCompressedKeys: recoverCompressedKeys)
    }

    public init(
        messageData: Span<UInt8>, secretKey: SecretKey, additionalEntropy: [UInt8]? = nil,
        recoverCompressedKeys: Bool = true
    ) {
        self.init(
            hash: getMessageHash(messageData: messageData), secretKey: secretKey,
            recoverCompressedKeys: recoverCompressedKeys)
    }

    public init(
        messageData: [UInt8], secretKey: SecretKey, additionalEntropy: [UInt8]? = nil,
        recoverCompressedKeys: Bool = true
    ) {
        self.init(
            messageData: messageData.span, secretKey: secretKey, additionalEntropy: additionalEntropy,
            recoverCompressedKeys: recoverCompressedKeys)
    }

    public init(
        hash: Span<UInt8>, secretKey: SecretKey, additionalEntropy: [UInt8]? = nil, recoverCompressedKeys: Bool = true
    ) {
        precondition(hash.count == Self.hashLength)
        data = signRecoverable(hash: hash, secretKey: secretKey, compressedPubkeys: recoverCompressedKeys)
        assert(data.count == Self.recoverableSignatureLength)
    }

    public init(
        hash: [UInt8], secretKey: SecretKey, additionalEntropy: [UInt8]? = nil, recoverCompressedKeys: Bool = true
    ) {
        self.init(
            hash: hash.span, secretKey: secretKey, additionalEntropy: additionalEntropy,
            recoverCompressedKeys: recoverCompressedKeys)
    }

    public init?(_ hex: String) {
        guard let data = [UInt8](hex: hex) else {
            return nil
        }
        self.init(data)
    }

    public init?(_ data: Span<UInt8>) {
        guard data.count == Self.recoverableSignatureLength else {
            return nil
        }
        self.data = [UInt8](data.bytes)
    }

    public init?(_ data: [UInt8]) {
        self.init(data.span)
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

    /// Verifies that this recoverable signature was produced for `hash` by `pubkey`.
    ///
    /// The signature's recovery header commits to the public key encoding (compressed or uncompressed),
    /// so verification compares the recovered key's serialized form to `pubkey` exactly.
    public func verify(hash: Span<UInt8>, pubkey: PublicKey) -> Bool {
        assert(hash.count == Self.hashLength)
        guard let recovered = internalRecoverPubkey(sigData: data, hash: hash) else { return false }
        return recovered == pubkey.data
    }

    public func recoverPubkey(from message: String) -> PublicKey? {
        recoverPubkey(messageData: Array(message.utf8))
    }

    public func recoverPubkey(messageData: Span<UInt8>) -> PublicKey? {
        recoverPubkey(hash: getMessageHash(messageData: messageData).span)
    }

    public func recoverPubkey(messageData: [UInt8]) -> PublicKey? {
        recoverPubkey(messageData: messageData.span)
    }

    public func recoverPubkey(hash: Span<UInt8>) -> PublicKey? {
        guard let pubkeyData = internalRecoverPubkey(sigData: data, hash: hash) else {
            return nil
        }
        return PublicKey(pubkeyData)
    }

    /// Actually hash256
    static let hashLength = SHA256d.Digest.byteCount

    /// ECDSA Compact Signature with recoverable public key
    public static let recoverableSignatureLength = 65
}

// MARK: - Some helper functions

private func getMessageHash(messageData: Span<UInt8>) -> [UInt8] {
    Array(SHA256d.hash(bytes: compactRecoverableMessage(messageData).span.bytes))
}

/// Text used to signify that a signed message follows and to prevent inadvertently signing a transaction.
///
/// Used by `compactRecoverableMessage()`.
private let messageMagic = "\u{18}Bitcoin Signed Message:\n"

/// Used for original Bitcoin message signing protocol.
private func compactRecoverableMessage(_ messageData: Span<UInt8>) -> [UInt8] {
    var prefixed = Array(messageMagic.utf8) + VarInt(messageData.count).data
    for byte in messageData { prefixed.append(byte) }
    return prefixed
}

/// Produces an ECDSA signature that is compact and from which a public key can be recovered.
///
/// Requires global signing context to be initialized.
private func signRecoverable(hash: Span<UInt8>, secretKey: SecretKey, compressedPubkeys: Bool) -> [UInt8] {
    var rsig = CollectionOfOne(ECDSARecoverableSignature())
    var rsigSpan = rsig.mutableSpan
    guard
        eccSigningContext.ecdsaSignRecoverable(
            sig: &rsigSpan, msghash32: hash, seckey: secretKey.data.span, noncefp: .rfc6979) != 0
    else {
        preconditionFailure()
    }

    var sigBytes = [UInt8](repeating: 0, count: RecoverableSignature.recoverableSignatureLength - 1)
    var sigBytesSpan = sigBytes.mutableSpan
    var rec = CollectionOfOne(Int32(-1))
    var recSpan = rec.mutableSpan
    guard
        eccSigningContext.ecdsaRecoverableSignatureSerializeCompact(
            output64: &sigBytesSpan, recid: &recSpan, sig: rsig.span) != 0
    else {
        preconditionFailure()
    }

    let recID = rec[0]
    precondition(recID >= 0 && recID < UInt8.max - 27 - (compressedPubkeys ? 4 : 0))
    let firstByte = UInt8(27 + recID + (compressedPubkeys ? 4 : 0))

    // Additional verification step to prevent using a potentially corrupted signature

    var pubkey = CollectionOfOne(Pubkey())
    var pubkeySpan = pubkey.mutableSpan
    guard eccSigningContext.ecPubkeyCreate(&pubkeySpan, secretKey: secretKey.data.span) != 0 else {
        preconditionFailure()
    }

    var recoveredPubkey = CollectionOfOne(Pubkey())
    var recoveredPubkeySpan = recoveredPubkey.mutableSpan
    guard SECP256K1Context.shared.ecdsaRecover(pubkey: &recoveredPubkeySpan, sig: rsig.span, msghash32: hash) != 0
    else {
        preconditionFailure()
    }

    guard SECP256K1Context.shared.ecPubkeyCmp(pubkey1: pubkey.span, pubkey2: recoveredPubkey.span) == 0 else {
        preconditionFailure()
    }
    return [firstByte] + sigBytes
}

/// Recovers public key from signature which also verifies the signature as valid.
private func internalRecoverPubkey(sigData: [UInt8], hash: Span<UInt8>) -> [UInt8]? {
    precondition(sigData.count == RecoverableSignature.recoverableSignatureLength) // throw?

    let recid = Int32((sigData[0] - 27) & 3)
    let comp = ((sigData[0] - 27) & 4) != 0

    let sigSansPrefix = sigData.span.extracting(1..<sigData.count)
    var sig = CollectionOfOne(ECDSARecoverableSignature())
    var sigSpan = sig.mutableSpan
    guard
        SECP256K1Context.shared.ecdsaRecoverableSignatureParseCompact(
            sig: &sigSpan, input64: sigSansPrefix, recid: recid) != 0
    else {
        preconditionFailure() // throw?
    }

    var pubkey = CollectionOfOne(Pubkey())
    var pubkeySpan = pubkey.mutableSpan
    guard SECP256K1Context.shared.ecdsaRecover(pubkey: &pubkeySpan, sig: sig.span, msghash32: hash) != 0 else {
        return nil
    }

    var pub = [UInt8](repeating: 0, count: PublicKey.uncompressedLength)
    var length = CollectionOfOne(pub.count)
    var pubSpan = pub.mutableSpan
    var lengthSpan = length.mutableSpan

    guard
        SECP256K1Context.shared.ecPubkeySerialize(
            output: &pubSpan, outputlen: &lengthSpan, pubkey: pubkey.span,
            flags: UInt32(comp ? SECP256K1_EC_COMPRESSED : SECP256K1_EC_UNCOMPRESSED)) != 0
    else {
        preconditionFailure()
    }
    precondition(length[0] == (comp ? PublicKey.compressedLength : PublicKey.uncompressedLength))
    return Array(pub.prefix(length[0]))
}

extension SECP256K1Context {
    fileprivate func ecdsaSignRecoverable(
        sig: inout MutableSpan<ECDSARecoverableSignature>, msghash32: Span<UInt8>, seckey: Span<UInt8>,
        noncefp: NonceFunction?
    ) -> Int32 {
        unsafe self.ecdsaSignRecoverable(sig: &sig, msghash32: msghash32, seckey: seckey, noncefp: noncefp, ndata: nil)
    }
}
