import CSECP256K1
import Crypto

extension ECDSASignature {
    /// Supported ECDSA serialization formats.
    public enum Format: Equatable, Sendable {
        case full, compact
    }
}

/// Elliptic curve SECP256K1 signature supporting ECDSA algorithms.
public struct ECDSASignature: Equatable, Sendable, CustomStringConvertible {
    public init?(message: String, secretKey: SecretKey, format: Format = .full) {
        self.init(messageData: Array(message.utf8), secretKey: secretKey, format: format)
    }

    public init(messageData: Span<UInt8>, secretKey: SecretKey, format: Format = .full) {
        self.init(hash: getMessageHash(messageData: messageData), secretKey: secretKey, format: format)
    }

    public init(messageData: [UInt8], secretKey: SecretKey, format: Format = .full) {
        self.init(messageData: messageData.span, secretKey: secretKey, format: format)
    }

    /// Signs `hash`, which must be 32 bytes.
    public init(hash: Span<UInt8>, secretKey: SecretKey, format: Format = .full) {
        precondition(hash.count == Self.hashLength, "An ECDSA signature hash must be 32 bytes")
        switch format {
        case .full:
            data = signECDSA(hash: hash, secretKey: secretKey)
        case .compact:
            data = signCompact(hash: hash, secretKey: secretKey)
        }
        self.format = format
    }

    public init(hash: [UInt8], secretKey: SecretKey, format: Format = .full) {
        self.init(hash: hash.span, secretKey: secretKey, format: format)
    }

    public init?(_ hex: String, format: Format = .full) {
        guard let data = [UInt8](hex: hex) else {
            return nil
        }
        self.init(data, format: format)
    }

    public init?(_ data: [UInt8], format: Format = .full) {
        self.init(data.span, format: format)
    }

    public init?(_ data: Span<UInt8>, format: Format = .full) {
        switch format {
        case .full:
            // Lax DER, as Bitcoin Core accepts it: the signatures in the blockchain from before BIP66 include format
            // violations. Strict DER is checked separately (`isEncodingValid`) where consensus requires it.
            guard data.count >= Self.ecdsaSignatureMinLength && data.count <= Self.ecdsaSignatureMaxLength,
                ecdsaSignatureParseDERLax(data) != nil
            else {
                return nil
            }
            self.data = [UInt8](data.bytes)
        case .compact:
            guard data.count == Self.compactSignatureLength else {
                return nil // This check covers high R because there would be 1 extra byte.
            }
            let bytes = [UInt8](data.bytes)
            // Rejects R or S at or above the curve order, which don't parse, and high S.
            guard internalIsLowS(compactSignatureData: bytes) else {
                return nil
            }
            self.data = bytes
        }
        self.format = format
    }

    public let data: [UInt8]
    public let format: Format

    public var description: String {
        data.hex
    }

    package var base64: String {
        Base64.encode(data)
    }

    public var isLowS: Bool {
        switch format {
        case .full:
            internalIsLowS(laxSignatureData: data.span)
        case .compact:
            internalIsLowS(compactSignatureData: data)
        }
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

    /// Whether this is a valid signature of `hash` by `pubkey`; `false` for a hash that isn't 32 bytes.
    public func verify(hash: Span<UInt8>, pubkey: PublicKey) -> Bool {
        guard hash.count == Self.hashLength else { return false }
        switch format {
        case .full:
            return verifyECDSA(sigData: data, hash: hash, pubkey: pubkey)
        case .compact:
            return verifyCompact(sigData: data, hash: hash, pubkey: pubkey)
        }
    }

    /// A canonical signature exists of: <30> <total len> <02> <len R> <R> <02> <len S> <S> <hashtype>
    /// Where R and S are not negative (their first byte has its highest bit not set), and not
    /// excessively padded (do not start with a 0 byte, unless an otherwise negative number follows,
    /// in which case a single 0 byte is necessary and even required).
    ///
    /// See https://bitcointalk.org/index.php?topic=8392.msg127623#msg127623
    ///
    /// This function is consensus-critical since BIP66.
    ///
    /// Always `false` for a compact signature, which isn't DER.
    public var isEncodingValid: Bool {
        format == .full && Self.isStrictDER(data.span)
    }

    /// Whether `bytes`, a signature without its sighash type byte, is in strict DER (BIP66).
    ///
    /// Script evaluation checks this on the raw bytes before it parses them, as Bitcoin Core does, so a signature
    /// that isn't DER at all fails with an encoding error rather than as an invalid signature.
    package static func isStrictDER(_ bytes: [UInt8]) -> Bool {
        isStrictDER(bytes.span)
    }

    package static func isStrictDER(_ data: Span<UInt8>) -> Bool {
        // Format: 0x30 [total-length] 0x02 [R-length] [R] 0x02 [S-length] [S]
        // * total-length: 1-byte length descriptor of everything that follows.
        // * R-length: 1-byte length descriptor of the R value that follows.
        // * R: arbitrary-length big-endian encoded R value. It must use the shortest
        //   possible encoding for a positive integer (which means no null bytes at
        //   the start, except a single one when the next byte has its highest bit set).
        // * S-length: 1-byte length descriptor of the S value that follows.
        // * S: arbitrary-length big-endian encoded S value. The same rules apply.
        // Minimum and maximum size constraints.
        guard
            data.count >= ECDSASignature.ecdsaSignatureMinLength && data.count <= ECDSASignature.ecdsaSignatureMaxLength
        else {
            return false
        }

        let start = 0

        // A signature is of type 0x30 (compound).
        if data[start] != 0x30 { return false }

        // Make sure the length covers the entire signature.
        if data[start + 1] != data.count - 2 { return false }

        // Extract the length of the R element.
        let lenR = Int(data[start + 3])

        // Make sure the length of the S element is still inside the signature.
        if 4 + lenR >= data.count { return false }

        // Extract the length of the S element.
        let lenS = Int(data[start + 5 + lenR])

        // Verify that the length of the signature matches the sum of the length
        // of the elements.
        if lenR + lenS + 6 != data.count { return false }

        // Check whether the R element is an integer.
        if data[start + 2] != 0x02 { return false }

        // Zero-length integers are not allowed for R.
        if lenR == 0 { return false }

        // Negative numbers are not allowed for R.
        if data[start + 4] & 0x80 != 0 { return false }

        // Null bytes at the start of R are not allowed, unless R would
        // otherwise be interpreted as a negative number.
        if lenR > 1 && data[start + 4] == 0x00 && data[start + 5] & 0x80 == 0 { return false }

        // Check whether the S element is an integer.
        if data[start + lenR + 4] != 0x02 { return false }

        // Zero-length integers are not allowed for S.
        if lenS == 0 { return false }

        // Negative numbers are not allowed for S.
        if data[start + lenR + 6] & 0x80 != 0 { return false }

        // Null bytes at the start of S are not allowed, unless S would otherwise be
        // interpreted as a negative number.
        if lenS > 1 && data[start + lenR + 6] == 0x00 && data[start + lenR + 7] & 0x80 == 0 { return false }
        return true
    }

    /// Actually hash256
    static let hashLength = SHA256d.Digest.byteCount

    /// Non-canonical ECDSA signature serializations can grow up to 72 bytes without the sighash type 1-byte extension.
    public static let ecdsaSignatureMaxLength = 72
    public static let ecdsaSignatureMinLength = 8

    /// ECDSA Compact Signature (with non-recoverable public key)
    public static let compactSignatureLength = 64
}

// MARK: - Some helper functions

private func getMessageHash(messageData: Span<UInt8>) -> [UInt8] {
    Array(SHA256d.hash(bytes: messageData.bytes))
}

// MARK: - ECDSA Compact

/// Creates an ECDSA signature with low R value and returns its 64-byte compact (public key non-recoverable) serialization.
///
/// The generated signature will be verified before this function can return.
///
/// Note: This function requires global signing context to be initialized.
///
/// - Parameters:
///   - hash: 32-byte message hash data.
///   - secretKey: 32-byte secret key data.
/// - Returns: 64-byte compact signature data.
///
private func signCompact(hash: Span<UInt8>, secretKey: SecretKey, requireLowR: Bool = true) -> [UInt8] {
    let testCase = UInt32(0) // Private function not being tested currently

    let secretKeyBytes = secretKey.data

    precondition(hash.count == ECDSASignature.hashLength)
    precondition(secretKeyBytes.count == SecretKey.keyLength)

    var extraEntropy = [UInt8](repeating: 0, count: 32)
    writeLE32(&extraEntropy, testCase)

    var sig = CollectionOfOne(CSECP256K1::ECDSASignature())
    var counter = UInt32(0)

    var done = false
    repeat {
        if counter > 0 {
            writeLE32(&extraEntropy, counter)
        }
        var sigSpan = sig.mutableSpan
        guard
            eccSigningContext.ecdsaSign(
                &sigSpan, messageHash: hash, secretKey: secretKeyBytes.span, nonceFunction: NonceFunction.rfc6979,
                nonce: counter > 1 || (requireLowR && testCase != 0) ? extraEntropy : nil) != 0
        else {
            preconditionFailure()
        }
        counter += 1
        done = !requireLowR || isLowR(sig)
    } while !done

    // Additional verification step to prevent using a potentially corrupted signature
    var pubkey = CollectionOfOne(Pubkey())
    var pubkeySpan = pubkey.mutableSpan
    guard eccSigningContext.ecPubkeyCreate(&pubkeySpan, secretKey: secretKeyBytes.span) != 0 else {
        preconditionFailure()
    }
    guard SECP256K1Context.shared.ecdsaVerify(sig.span, messageHash: hash, publicKey: pubkey.span) != 0 else {
        preconditionFailure()
    }

    var sigBytes = [UInt8](repeating: 0, count: ECDSASignature.compactSignatureLength)
    var sigBytesSpan = sigBytes.mutableSpan
    guard SECP256K1Context.shared.ecdsaSignatureSerializeCompact(into: &sigBytesSpan, sig.span) != 0 else {
        preconditionFailure()
    }

    precondition(sigBytes.count == ECDSASignature.compactSignatureLength)
    return sigBytes
}

private func verifyCompact(sigData: [UInt8], hash: Span<UInt8>, pubkey: PublicKey) -> Bool {
    let sigBytes = sigData

    precondition(sigData.count == ECDSASignature.compactSignatureLength)
    precondition(hash.count == ECDSASignature.hashLength)

    var sig = CollectionOfOne(CSECP256K1::ECDSASignature())
    var sigSpan = sig.mutableSpan
    guard SECP256K1Context.shared.ecdsaSignatureParseCompact(&sigSpan, compact: sigBytes.span) != 0 else {
        return false
    }

    var parsedPubkey = CollectionOfOne(Pubkey())
    var parsedPubkeySpan = parsedPubkey.mutableSpan
    guard SECP256K1Context.shared.ecPubkeyParse(&parsedPubkeySpan, from: pubkey.data.span) != 0 else {
        return false
    }

    return SECP256K1Context.shared.ecdsaVerify(sig.span, messageHash: hash, publicKey: parsedPubkey.span) != 0
}

// MARK: - ECDSA

/// Requires global signing context to be initialized.
private func signECDSA(hash: Span<UInt8>, secretKey: SecretKey) -> [UInt8] {
    let testCase = UInt32(0) // Private function not being tested currently

    precondition(hash.count == ECDSASignature.hashLength)
    let secretKeyBytes = secretKey.data

    var extraEntropy = [UInt8](repeating: 0, count: 32)
    writeLE32(&extraEntropy, testCase)
    var sig = CollectionOfOne(CSECP256K1::ECDSASignature())
    var counter = UInt32(0)

    var done = false
    repeat {
        if counter > 0 {
            writeLE32(&extraEntropy, counter)
        }
        var sigSpan = sig.mutableSpan
        guard
            eccSigningContext.ecdsaSign(
                &sigSpan, messageHash: hash, secretKey: secretKeyBytes.span, nonceFunction: NonceFunction.rfc6979,
                nonce: counter > 1 || testCase != 0 ? extraEntropy : nil) != 0
        else {
            preconditionFailure()
        }
        counter += 1
        done = isLowR(sig)
    } while !done

    var sigBytes = [UInt8](repeating: 0, count: ECDSASignature.ecdsaSignatureMaxLength)
    var sigBytesCount = CollectionOfOne(sigBytes.count)
    var sigBytesSpan = sigBytes.mutableSpan
    var sigBytesCountSpan = sigBytesCount.mutableSpan

    guard
        SECP256K1Context.shared.ecdsaSignatureSerializeDER(
            output: &sigBytesSpan, outputlen: &sigBytesCountSpan, sig: sig.span) != 0
    else {
        preconditionFailure()
    }

    // Resize (shrink) if necessary
    let sigShrunken = Array(sigBytes.prefix(sigBytesCount[0]))

    // Additional verification step to prevent using a potentially corrupted signature
    var pubkey = CollectionOfOne(Pubkey())
    var pubkeySpan = pubkey.mutableSpan
    guard eccSigningContext.ecPubkeyCreate(&pubkeySpan, secretKey: secretKeyBytes.span) != 0 else {
        preconditionFailure()
    }

    guard SECP256K1Context.shared.ecdsaVerify(sig.span, messageHash: hash, publicKey: pubkey.span) != 0 else {
        preconditionFailure()
    }

    return sigShrunken
}

/// Verifies a signature using a public key.
private func verifyECDSA(sigData: [UInt8], hash: Span<UInt8>, pubkey: PublicKey) -> Bool {
    // TODO-090: Verify public key normalization assumption
    // guard !pubkey.data.isEmpty else { return false }

    guard let sig = ecdsaSignatureParseDERLax(sigData) else {
        return false
    }

    var sigNormalized = CollectionOfOne(CSECP256K1::ECDSASignature())
    var sigNormalizedSpan: MutableSpan<CSECP256K1::ECDSASignature>? = sigNormalized.mutableSpan
    _ = SECP256K1Context.shared.ecdsaSignatureNormalize(sigout: &sigNormalizedSpan, sigin: CollectionOfOne(sig).span)

    var parsedPubkey = CollectionOfOne(Pubkey())
    var parsedPubkeySpan = parsedPubkey.mutableSpan
    guard SECP256K1Context.shared.ecPubkeyParse(&parsedPubkeySpan, from: pubkey.data.span) != 0 else {
        return false
    }

    return SECP256K1Context.shared.ecdsaVerify(sigNormalized.span, messageHash: hash, publicKey: parsedPubkey.span) != 0
}

// Check that the sig has a low R value and will be less than 71 bytes
private func isLowR(_ sig: CollectionOfOne<CSECP256K1::ECDSASignature>) -> Bool {
    var compactSig = [UInt8](repeating: 0, count: 64)
    var compactSigSpan = compactSig.mutableSpan
    guard SECP256K1Context.shared.ecdsaSignatureSerializeCompact(into: &compactSigSpan, sig.span) != 0 else {
        preconditionFailure()
    }

    // In DER serialization, all values are interpreted as big-endian, signed integers. The highest bit in the integer indicates
    // its signed-ness; 0 is positive, 1 is negative. When the value is interpreted as a negative integer, it must be converted
    // to a positive value by prepending a 0x00 byte so that the highest bit is 0. We can avoid this prepending by ensuring that
    // our highest bit is always 0, and thus we must check that the first byte is less than 0x80.
    return compactSig[0] < 0x80
}

private func internalIsLowS(compactSignatureData: [UInt8]) -> Bool {
    var sig = CollectionOfOne(CSECP256K1::ECDSASignature())
    var sigSpan = sig.mutableSpan
    guard SECP256K1Context.shared.ecdsaSignatureParseCompact(&sigSpan, compact: compactSignatureData.span) != 0 else {
        return false
    }

    var emptySpan = MutableSpan<CSECP256K1::ECDSASignature>?.none
    let normalizationOccurred = SECP256K1Context.shared.ecdsaSignatureNormalize(sigout: &emptySpan, sigin: sig.span)
    return normalizationOccurred == 0
}

private func internalIsLowS(laxSignatureData: Span<UInt8>) -> Bool {
    guard let sig = ecdsaSignatureParseDERLax(laxSignatureData) else {
        return false
    }
    let sigCollection = CollectionOfOne(sig)
    var emptySpan = MutableSpan<CSECP256K1::ECDSASignature>?.none
    let normalizationOccurred = SECP256K1Context.shared.ecdsaSignatureNormalize(
        sigout: &emptySpan, sigin: sigCollection.span)
    return normalizationOccurred == 0
}

private func writeLE32(_ destination: inout [UInt8], _ x: UInt32) {
    precondition(destination.count >= 4)
    var extraEntropySpan = destination.mutableSpan
    var extraEntropyBytes = extraEntropySpan.mutableBytes
    extraEntropyBytes.storeBytes(of: x.littleEndian, toByteOffset: 0, as: UInt32.self, .littleEndian)
}

extension SECP256K1Context {
    fileprivate func ecdsaSign(
        _ sig: inout MutableSpan<CSECP256K1::ECDSASignature>, messageHash msghash32: Span<UInt8>,
        secretKey seckey: Span<UInt8>, nonceFunction noncefp: NonceFunction?, nonce ndata: [UInt8]?
    ) -> Int32 {
        unsafe self.ecdsaSign(&sig, messageHash: msghash32, secretKey: seckey, nonceFunction: noncefp, nonceData: ndata)
    }
}
