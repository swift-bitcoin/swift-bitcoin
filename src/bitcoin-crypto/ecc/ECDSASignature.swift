import CSECP256K1
import Crypto

/// An ECDSA signature on the secp256k1 curve, as legacy and segwit v0 Bitcoin transactions use.
///
/// Create one by signing with ``SecretKey/ecdsaSignature(for:)`` or ``SecretKey/ecdsaSignature(forHash:)-(Collection<UInt8>)``, or
/// parse one with ``init(derRepresentation:)-(Collection<UInt8>)`` or ``init(rawRepresentation:)-(Collection<UInt8>)``. Verify it with
/// ``PublicKey/isValidSignature(_:for:)-(ECDSASignature,_)``.
///
/// A signature has two encodings. Transactions carry the variable-length DER encoding,
/// ``derRepresentation``, and other protocols the 64-byte ``rawRepresentation``, R followed by S. A signature parsed
/// from DER keeps the exact bytes it was parsed from, so a signature from a transaction serializes back unchanged even
/// when it isn't strict DER (``isStrictDER``).
public struct ECDSASignature: Equatable, Sendable, CustomStringConvertible {
    /// How the signature's bytes are encoded.
    package enum Encoding: Equatable, Sendable {
        /// DER, possibly with the format violations Bitcoin's lax DER parser accepts.
        case der
        /// R and S, 32 bytes each.
        case raw
    }

    /// Creates a signature from its DER encoding, as transactions carry it, without the sighash type byte.
    ///
    /// Parsing is lax, as Bitcoin Core's is: it accepts the format violations found in signatures from before BIP66,
    /// such as excess padding or bytes after the signature. Check ``isStrictDER`` where strict DER is required.
    ///
    /// - Parameter derRepresentation: From 8 to 72 bytes of DER.
    /// - Returns: `nil` if the bytes don't parse as a signature, even laxly.
    public init?(derRepresentation: some Collection<UInt8>) {
        self.init(derRepresentation: Array(derRepresentation).span)
    }

    package init?(derRepresentation: Span<UInt8>) {
        guard derRepresentation.count >= Self.minDERLength && derRepresentation.count <= Self.maxDERLength,
            ecdsaSignatureParseDERLax(derRepresentation) != nil
        else {
            return nil
        }
        self.data = [UInt8](derRepresentation.bytes)
        self.encoding = .der
    }

    /// Creates a signature from its 64-byte raw encoding: R then S, each a 32-byte big-endian number.
    ///
    /// - Parameter rawRepresentation: The 64 bytes of R and S.
    /// - Returns: `nil` unless `rawRepresentation` is 64 bytes, R and S are below the curve order, and S is in the
    ///   lower half of it (low S, as Bitcoin requires).
    public init?(rawRepresentation: some Collection<UInt8>) {
        self.init(rawRepresentation: Array(rawRepresentation).span)
    }

    package init?(rawRepresentation: Span<UInt8>) {
        guard rawRepresentation.count == Self.rawLength else {
            return nil
        }
        let bytes = [UInt8](rawRepresentation.bytes)
        guard let parsed = parseCompact(bytes.span), !normalizes(parsed) else {
            return nil
        }
        self.data = bytes
        self.encoding = .raw
    }

    /// Creates a signature from the hexadecimal digits of its ``derRepresentation``, in either case.
    ///
    /// - Returns: `nil` unless `hex` is hexadecimal and its bytes parse, as for ``init(derRepresentation:)-(Collection<UInt8>)``.
    public init?(hex: String) {
        guard let data = [UInt8](hex: hex) else {
            return nil
        }
        self.init(derRepresentation: data.span)
    }

    /// Signs `hash`, which must be 32 bytes.
    package init(hash: Span<UInt8>, secretKey: SecretKey) {
        precondition(hash.count == Self.hashLength, "An ECDSA signature hash must be 32 bytes")
        self.data = signECDSA(hash: hash, secretKey: secretKey)
        self.encoding = .der
    }

    /// The signature's bytes, in ``encoding``.
    package let data: [UInt8]

    /// How ``data`` is encoded.
    package let encoding: Encoding

    /// The signature's DER encoding, without a sighash type byte.
    ///
    /// For a signature parsed from DER, the exact bytes it was parsed from.
    public var derRepresentation: [UInt8] {
        switch encoding {
        case .der: data
        case .raw: serializeDER(parsed)
        }
    }

    /// The signature's 64-byte raw encoding: R then S, each a 32-byte big-endian number.
    public var rawRepresentation: [UInt8] {
        switch encoding {
        case .der: serializeCompact(parsed)
        case .raw: data
        }
    }

    /// The hexadecimal digits of ``derRepresentation``.
    public var description: String {
        derRepresentation.hex
    }

    /// The signature in Base64, as some tools display signatures.
    package var base64: String {
        Base64.encode(data)
    }

    /// Whether S is in the lower half of the curve order, as Bitcoin's standardness rules (BIP62) and segwit
    /// require.
    ///
    /// For every signature (R, S) there's an equally valid (R, -S); requiring low S makes the encoding unique.
    /// Signatures from ``SecretKey`` always have low S.
    public var isLowS: Bool {
        !normalizes(parsed)
    }

    /// Whether ``derRepresentation`` is strict DER, as BIP66 requires of signatures in transactions.
    ///
    /// Strict DER means the shortest encoding of two positive integers, with nothing after them. Signatures from
    /// ``SecretKey`` and from ``init(rawRepresentation:)-(Collection<UInt8>)`` are always strict DER.
    public var isStrictDER: Bool {
        encoding == .raw || Self.isStrictDER(data.span)
    }

    /// The signature parsed for libsecp256k1. Creating a signature checks that it parses.
    private var parsed: CSECP256K1::ECDSASignature {
        let parsed =
            switch encoding {
            case .der: ecdsaSignatureParseDERLax(data.span)
            case .raw: parseCompact(data.span)
            }
        guard let parsed else {
            preconditionFailure("A signature is checked to parse when it's created")
        }
        return parsed
    }

    /// Whether this is a valid signature of `hash` by `publicKey`; `false` for a hash that isn't 32 bytes.
    ///
    /// High S values are accepted, as Bitcoin's consensus rules do: the signature is normalized first.
    package func verify(hash: Span<UInt8>, publicKey: PublicKey) -> Bool {
        guard hash.count == Self.hashLength else { return false }
        var parsedPublicKey = CollectionOfOne(Pubkey())
        var parsedPublicKeySpan = parsedPublicKey.mutableSpan
        guard SECP256K1Context.shared.ecPubkeyParse(&parsedPublicKeySpan, from: publicKey.data.span) != 0 else {
            return false
        }
        var normalized = CollectionOfOne(CSECP256K1::ECDSASignature())
        var normalizedSpan: MutableSpan<CSECP256K1::ECDSASignature>? = normalized.mutableSpan
        _ = SECP256K1Context.shared.ecdsaSignatureNormalize(sigout: &normalizedSpan, sigin: CollectionOfOne(parsed).span)
        return SECP256K1Context.shared.ecdsaVerify(
            normalized.span, messageHash: hash, publicKey: parsedPublicKey.span) != 0
    }

    /// Whether `bytes`, a signature without its sighash type byte, is in strict DER (BIP66).
    ///
    /// A canonical signature is `30 <total length> 02 <length of R> <R> 02 <length of S> <S>`, where R and S are
    /// not negative (their first byte doesn't have its highest bit set) and not padded (they don't start with a zero
    /// byte unless the next byte has its highest bit set). See
    /// https://bitcointalk.org/index.php?topic=8392.msg127623#msg127623
    ///
    /// Consensus-critical since BIP66. Script evaluation checks this on the raw bytes before it parses them, as
    /// Bitcoin Core does, so a signature that isn't DER at all fails with an encoding error rather than as an invalid
    /// signature.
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
            data.count >= ECDSASignature.minDERLength && data.count <= ECDSASignature.maxDERLength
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

    /// The length of a hash that ECDSA signs, in bytes.
    static let hashLength = SHA256d.Digest.byteCount

    /// The longest DER signature, without a sighash type byte. Lax DER can be longer than strict DER's 72-byte
    /// maximum only by format violations, which Bitcoin Core rejects beyond 72 bytes too.
    package static let maxDERLength = 72

    /// The shortest DER signature, without a sighash type byte.
    package static let minDERLength = 8

    /// The length of ``rawRepresentation``.
    package static let rawLength = 64
}

// MARK: - Parsing and serialization

/// Parses a 64-byte raw signature; `nil` if R or S isn't below the curve order.
private func parseCompact(_ bytes: Span<UInt8>) -> CSECP256K1::ECDSASignature? {
    var sig = CollectionOfOne(CSECP256K1::ECDSASignature())
    var sigSpan = sig.mutableSpan
    guard SECP256K1Context.shared.ecdsaSignatureParseCompact(&sigSpan, compact: bytes) != 0 else {
        return nil
    }
    return sig[0]
}

/// Whether normalizing would change `sig`, which is whether its S is high.
private func normalizes(_ sig: CSECP256K1::ECDSASignature) -> Bool {
    var noOutput = MutableSpan<CSECP256K1::ECDSASignature>?.none
    return SECP256K1Context.shared.ecdsaSignatureNormalize(sigout: &noOutput, sigin: CollectionOfOne(sig).span) != 0
}

/// The 64-byte raw encoding of `sig`.
private func serializeCompact(_ sig: CSECP256K1::ECDSASignature) -> [UInt8] {
    var bytes = [UInt8](repeating: 0, count: ECDSASignature.rawLength)
    var bytesSpan = bytes.mutableSpan
    guard SECP256K1Context.shared.ecdsaSignatureSerializeCompact(into: &bytesSpan, CollectionOfOne(sig).span) != 0
    else {
        preconditionFailure()
    }
    return bytes
}

/// The strict DER encoding of `sig`.
private func serializeDER(_ sig: CSECP256K1::ECDSASignature) -> [UInt8] {
    var bytes = [UInt8](repeating: 0, count: ECDSASignature.maxDERLength)
    var count = CollectionOfOne(bytes.count)
    var bytesSpan = bytes.mutableSpan
    var countSpan = count.mutableSpan
    guard
        SECP256K1Context.shared.ecdsaSignatureSerializeDER(
            output: &bytesSpan, outputlen: &countSpan, sig: CollectionOfOne(sig).span) != 0
    else {
        preconditionFailure()
    }
    return Array(bytes.prefix(count[0]))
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

    var sigBytes = [UInt8](repeating: 0, count: ECDSASignature.maxDERLength)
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
