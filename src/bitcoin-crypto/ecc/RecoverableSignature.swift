import CSECP256K1
import Crypto

/// An ECDSA signature from which the signer's public key can be recovered, as Bitcoin's signed messages use.
///
/// Sign a message with ``SecretKey/recoverableSignature(for:compressedPublicKey:)`` and share it as
/// ``base64EncodedString()``, the format of Bitcoin Core's `signmessage`. Whoever receives it recovers the signer's
/// key with ``recoverPublicKey(for:)``, or checks it against a known key with
/// ``PublicKey/isValidSignature(_:for:)-(RecoverableSignature,_)``.
///
/// ```swift
/// let signature = secretKey.recoverableSignature(for: "I own this address".utf8)
/// let shared = signature.base64EncodedString()
///
/// let received = RecoverableSignature(base64Encoded: shared)!
/// received.recoverPublicKey(for: "I own this address".utf8) == secretKey.publicKey // true
/// ```
public struct RecoverableSignature: Equatable, Sendable, CustomStringConvertible {
    /// Creates a signature from its 65 bytes: a header, then R and S.
    ///
    /// The header, from 27 to 34, encodes which of the candidate keys is the signer's and whether it's compressed.
    ///
    /// - Returns: `nil` unless `rawRepresentation` is 65 bytes, the header is from 27 to 34, and R and S are below
    ///   the curve order.
    public init?(rawRepresentation: some Collection<UInt8>) {
        self.init(Array(rawRepresentation).span)
    }

    /// Creates a signature from the Base64 encoding of its ``rawRepresentation``, as Bitcoin Core's
    /// `signmessage` produces and `verifymessage` reads.
    ///
    /// - Returns: `nil` unless `base64Encoded` is Base64 for bytes that ``init(rawRepresentation:)`` accepts.
    public init?(base64Encoded: String) {
        guard let data = Base64.decode(base64Encoded) else {
            return nil
        }
        self.init(data.span)
    }

    /// Creates a signature from the 130 hexadecimal digits of its ``rawRepresentation``, in either case.
    ///
    /// - Returns: `nil` unless `hex` is hexadecimal for bytes that ``init(rawRepresentation:)`` accepts.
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
        guard data.count == Self.byteCount, parseRecoverable(data) != nil else {
            return nil
        }
        self.data = [UInt8](data.bytes)
    }

    /// Signs `hash`, which must be 32 bytes.
    package init(hash: Span<UInt8>, secretKey: SecretKey, compressedPublicKey: Bool = true) {
        precondition(hash.count == Self.hashLength, "A recoverable signature hash must be 32 bytes")
        data = signRecoverable(hash: hash, secretKey: secretKey, compressedPubkeys: compressedPublicKey)
        assert(data.count == Self.byteCount)
    }

    /// The signature's 65 bytes.
    package let data: [UInt8]

    /// The signature's 65 bytes: a header from 27 to 34, then R and S as 32-byte big-endian numbers.
    public var rawRepresentation: [UInt8] { data }

    /// The hexadecimal digits of ``rawRepresentation``.
    public var description: String {
        data.hex
    }

    /// The Base64 encoding of ``rawRepresentation``, as Bitcoin Core's `signmessage` shows a signature.
    public func base64EncodedString() -> String {
        Base64.encode(data)
    }

    /// Recovers the public key that signed `message` in Bitcoin's signed-message format.
    ///
    /// Any signature recovers some key for any message, so compare the result to the key you expect, or check an
    /// address derived from it.
    ///
    /// - Parameter message: The message's bytes, such as `"text".utf8`.
    /// - Returns: The signer's public key, compressed or not as the signature says; `nil` if no key recovers.
    public func recoverPublicKey(for message: some Collection<UInt8>) -> PublicKey? {
        recoverPublicKey(forHash: Self.messageHash(message).span)
    }

    /// Recovers the public key that signed a 32-byte hash.
    ///
    /// - Returns: The signer's public key; `nil` for a hash that isn't 32 bytes, or if no key recovers.
    public func recoverPublicKey(forHash hash: some Collection<UInt8>) -> PublicKey? {
        recoverPublicKey(forHash: Array(hash).span)
    }

    package func recoverPublicKey(forHash hash: Span<UInt8>) -> PublicKey? {
        guard hash.count == Self.hashLength, let publicKeyData = internalRecoverPubkey(sigData: data, hash: hash) else {
            return nil
        }
        return PublicKey(publicKeyData)
    }

    /// Whether this signature of `hash` recovers to `publicKey`, in the same compressed or uncompressed form;
    /// `false` for a hash that isn't 32 bytes.
    package func verify(hash: Span<UInt8>, publicKey: PublicKey) -> Bool {
        guard hash.count == Self.hashLength, let recovered = internalRecoverPubkey(sigData: data, hash: hash) else {
            return false
        }
        return recovered == publicKey.data
    }

    /// The hash that a recoverable signature of `message` signs: ``SHA256d`` of the message in Bitcoin's
    /// signed-message format.
    static func messageHash(_ message: some Collection<UInt8>) -> [UInt8] {
        var prefixed = Array(messageMagic.utf8)
        prefixed.append(contentsOf: VarInt(message.count).data)
        prefixed.append(contentsOf: message)
        return Array(SHA256d.hash(bytes: prefixed.span.bytes))
    }

    /// The length of a hash that a recoverable signature signs, in bytes.
    static let hashLength = SHA256d.Digest.byteCount

    /// The length of a signature, in bytes.
    package static let byteCount = 65
}

/// Text used to signify that a signed message follows and to prevent inadvertently signing a transaction.
private let messageMagic = "\u{18}Bitcoin Signed Message:\n"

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

    var sigBytes = [UInt8](repeating: 0, count: RecoverableSignature.byteCount - 1)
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

/// Parses a 65-byte recoverable signature: a header byte from 27 to 34, which encodes the recovery ID and whether the
/// key is compressed, then the 64-byte compact signature. `nil` if either isn't valid.
private func parseRecoverable(
    _ sigData: Span<UInt8>
) -> (sig: CollectionOfOne<ECDSARecoverableSignature>, compressed: Bool)? {
    guard sigData.count == RecoverableSignature.byteCount,
        (27...34).contains(sigData[0])
    else {
        return nil
    }
    let header = sigData[0] - 27
    let recid = Int32(header & 3)
    var sig = CollectionOfOne(ECDSARecoverableSignature())
    var sigSpan = sig.mutableSpan
    guard
        SECP256K1Context.shared.ecdsaRecoverableSignatureParseCompact(
            sig: &sigSpan, input64: sigData.extracting(1..<sigData.count), recid: recid) != 0
    else {
        return nil
    }
    return (sig, header & 4 != 0)
}

/// Recovers public key from signature which also verifies the signature as valid.
private func internalRecoverPubkey(sigData: [UInt8], hash: Span<UInt8>) -> [UInt8]? {
    guard let (sig, comp) = parseRecoverable(sigData.span) else {
        return nil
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
