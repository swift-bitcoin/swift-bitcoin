import CSECP256K1

/// A secp256k1 public key: the public half of a key pair, used to verify signatures.
///
/// Get one from a ``SecretKey/publicKey``, or parse one from its compressed (33-byte), uncompressed (65-byte) or
/// x-only (32-byte) encoding. Verify signatures with ``isValidSignature(_:for:)-(ECDSASignature,_)`` and its
/// overloads for ``SchnorrSignature`` and ``RecoverableSignature``.
///
/// A key remembers the encoding it was created from (``isCompressed``), because Bitcoin scripts commit to the exact
/// bytes: the same key compressed and uncompressed has different addresses. Two keys are equal only if their
/// encodings are too.
public struct PublicKey: Equatable, Hashable, Sendable, CustomStringConvertible {
    /// Derives the public key of a secret key, in compressed form.
    ///
    /// - Parameters:
    ///   - secretKey: The secret key.
    ///   - requireEvenY: Whether to negate the key if its Y coordinate is odd, giving the key that BIP340 x-only keys
    ///     stand for.
    package init(_ secretKey: SecretKey, requireEvenY: Bool = false) {
        if requireEvenY {
            var keypair = CollectionOfOne(Keypair())
            var keypairSpan = keypair.mutableSpan
            guard eccSigningContext.keypairCreate(keypair: &keypairSpan, seckey: secretKey.data.span) != 0 else {
                preconditionFailure()
            }
            var xonlyPubkey = CollectionOfOne(XOnlyPubkey())
            var xonlyPubkeySpan = xonlyPubkey.mutableSpan
            var paritySpan = MutableSpan<Int32>?.none
            guard
                SECP256K1Context.shared.keypairXOnlyPub(
                    pubkey: &xonlyPubkeySpan, pkParity: &paritySpan, keypair: keypair.span) != 0
            else {
                preconditionFailure()
            }
            var xonlyPubkeyBytes = [UInt8](repeating: 0, count: PublicKey.xOnlyLength)
            var xonlyPubkeyBytesSpan = xonlyPubkeyBytes.mutableSpan
            guard
                SECP256K1Context.shared.xonlyPubkeySerialize(output32: &xonlyPubkeyBytesSpan, pubkey: xonlyPubkey.span)
                    != 0
            else {
                preconditionFailure()
            }
            data = [Self.pubkeySerializationTagEven] + xonlyPubkeyBytes
            return
        }

        var pubkey = CollectionOfOne(Pubkey())
        var pubkeySpan = pubkey.mutableSpan
        guard eccSigningContext.ecPubkeyCreate(&pubkeySpan, secretKey: secretKey.data.span) != 0 else {
            preconditionFailure()
        }
        var pubkeyBytes = [UInt8](repeating: 0, count: Self.uncompressedLength)
        var length = CollectionOfOne(pubkeyBytes.count)
        var pubkeyBytesSpan = pubkeyBytes.mutableSpan
        var lengthSpan = length.mutableSpan

        guard
            SECP256K1Context.shared.ecPubkeySerialize(
                output: &pubkeyBytesSpan, outputlen: &lengthSpan, pubkey: pubkey.span,
                flags: UInt32(SECP256K1_EC_COMPRESSED)) != 0
        else {
            preconditionFailure()
        }
        assert(length[0] == Self.compressedLength)
        data = Array(pubkeyBytes.prefix(length[0]))
    }

    /// Creates a public key from its compressed encoding: `02` or `03`, for an even or odd Y coordinate, then the 32
    /// bytes of the X coordinate.
    ///
    /// - Returns: `nil` unless `compressedRepresentation` is 33 bytes in that format, for a point on the curve.
    public init?(compressedRepresentation: some Collection<UInt8>) {
        self.init(compressed: Array(compressedRepresentation).span, skipCheck: false)
    }

    /// Creates a public key from its uncompressed encoding, as ANSI X9.63 defines it: `04`, then the 32 bytes of
    /// the X coordinate and the 32 of the Y coordinate.
    ///
    /// Early Bitcoin transactions, the genesis block among them, use uncompressed keys.
    ///
    /// - Returns: `nil` unless `x963Representation` is 65 bytes in that format, for a point on the curve.
    public init?(x963Representation: some Collection<UInt8>) {
        self.init(uncompressed: Array(x963Representation).span, skipCheck: false)
    }

    /// Creates a public key from a BIP340 x-only key: the 32 bytes of its X coordinate.
    ///
    /// The key is in compressed form, with the Y coordinate whose parity `hasEvenY` gives. BIP340 and taproot take it
    /// to be even.
    ///
    /// - Parameters:
    ///   - xOnlyRepresentation: The 32 bytes of the X coordinate.
    ///   - hasEvenY: Whether the Y coordinate is even.
    /// - Returns: `nil` unless `xOnlyRepresentation` is 32 bytes and the X coordinate of a point on the curve.
    public init?(xOnlyRepresentation: some Collection<UInt8>, hasEvenY: Bool = true) {
        self.init(xOnly: Array(xOnlyRepresentation).span, hasEvenY: hasEvenY)
    }

    /// Creates a public key from the hexadecimal digits of its compressed or uncompressed encoding, in either case.
    ///
    /// - Returns: `nil` unless `hex` is hexadecimal for bytes that ``init(compressedRepresentation:)`` or
    ///   ``init(x963Representation:)`` accepts.
    public init?(hex: String) {
        guard let data = [UInt8](hex: hex) else {
            return nil
        }
        self.init(data)
    }

    package init?(xOnly data: [UInt8], hasEvenY: Bool = true) {
        self.init(xOnly: data.span, hasEvenY: hasEvenY)
    }

    package init?(xOnly data: Span<UInt8>, hasEvenY: Bool = true) {
        guard data.count == PublicKey.xOnlyLength else {
            return nil
        }
        self.data = [hasEvenY ? Self.pubkeySerializationTagEven : Self.pubkeySerializationTagOdd] + [UInt8](data.bytes)
        guard check(useXOnly: true) else { return nil }
    }

    package init?(compressed data: [UInt8]) {
        self.init(compressed: data, skipCheck: false)
    }

    package init?(compressed data: Span<UInt8>) {
        self.init(compressed: data, skipCheck: false)
    }

    /// Creates a public key from a compressed encoding, skipping the curve check when `skipCheck` is set.
    ///
    /// Script evaluation uses this to check only the encoding of a key, which consensus rules require of keys that
    /// may not be on the curve. A key made without the check can trap in operations that parse it.
    package init?(compressed data: [UInt8], skipCheck: Bool) {
        guard
            data.count == PublicKey.compressedLength
                && (data.first! == Self.pubkeySerializationTagEven || data.first! == Self.pubkeySerializationTagOdd)
        else { return nil }
        self.data = data
        if !skipCheck && !check() { return nil }
    }

    package init?(compressed data: Span<UInt8>, skipCheck: Bool) {
        guard
            data.count == PublicKey.compressedLength
                && (data[0] == Self.pubkeySerializationTagEven || data[0] == Self.pubkeySerializationTagOdd)
        else { return nil }
        self.data = [UInt8](data.bytes)
        if !skipCheck && !check() { return nil }
    }

    package init?(uncompressed data: [UInt8]) {
        self.init(uncompressed: data, skipCheck: false)
    }

    package init?(uncompressed data: Span<UInt8>) {
        self.init(uncompressed: data, skipCheck: false)
    }

    package init?(uncompressed data: [UInt8], skipCheck: Bool) {
        guard
            data.count == PublicKey.uncompressedLength && data.first! == Self.pubkeySerializationTagUncompressed
        else { return nil }
        self.data = data
        if !skipCheck && !check() { return nil }
    }

    package init?(uncompressed data: Span<UInt8>, skipCheck: Bool) {
        guard data.count == PublicKey.uncompressedLength && data[0] == Self.pubkeySerializationTagUncompressed else {
            return nil
        }
        self.data = [UInt8](data.bytes)
        if !skipCheck && !check() { return nil }
    }

    /// Creates a public key from its compressed or uncompressed encoding.
    package init?(_ data: [UInt8]) {
        self.init(data, skipCheck: false)
    }

    package init?(_ data: Span<UInt8>) {
        self.init(data, skipCheck: false)
    }

    package init?(_ data: [UInt8], skipCheck: Bool) {
        if data.count == PublicKey.uncompressedLength {
            self.init(uncompressed: data, skipCheck: skipCheck)
        } else {
            self.init(compressed: data, skipCheck: skipCheck)
        }
    }

    package init?(_ data: Span<UInt8>, skipCheck: Bool) {
        if data.count == PublicKey.uncompressedLength {
            self.init(uncompressed: data, skipCheck: skipCheck)
        } else {
            self.init(compressed: data, skipCheck: skipCheck)
        }
    }

    /// The key's encoding: compressed (33 bytes) or uncompressed (65 bytes).
    package let data: [UInt8]

    /// The hexadecimal digits of the key's encoding, compressed or uncompressed as it was created.
    public var description: String {
        data.hex
    }

    /// Whether the key was created from its compressed encoding, which is the one scripts and addresses use for it.
    ///
    /// Keys from ``SecretKey`` are compressed.
    public var isCompressed: Bool {
        data.count == Self.compressedLength
    }

    /// The key's 33-byte compressed encoding: `02` or `03`, for an even or odd Y coordinate, then the X coordinate.
    public var compressedRepresentation: [UInt8] {
        guard let compressed = compressedData else {
            preconditionFailure("A public key is checked to be on the curve when it's created")
        }
        return compressed
    }

    /// The key's 65-byte uncompressed encoding, as ANSI X9.63 defines it: `04`, then the X and Y coordinates.
    public var x963Representation: [UInt8] {
        guard let uncompressed = uncompressedData else {
            preconditionFailure("A public key is checked to be on the curve when it's created")
        }
        return uncompressed
    }

    /// The key's 32-byte X coordinate: its BIP340 x-only key, as Schnorr signatures and taproot use.
    ///
    /// The x-only key stands for the point with this X coordinate and an even Y coordinate, so it's only this key
    /// when ``hasEvenY`` is `true`. ``SecretKey/xOnlyPublicKey`` always is.
    public var xOnlyRepresentation: [UInt8] {
        Array(xOnlyData)
    }

    /// Checks this public key's validity by parsing it and thus verifying that it represents a point on the elliptic curve.
    ///
    /// - Parameter useXOnly: Uses the x-only version of the internal parser.
    /// - Returns: Whether the key is valid after running the check.
    package func check(useXOnly: Bool = false) -> Bool {
        // Alternatively `pubkeyData.withContiguousStorageIfAvailable { … }` can be used.
        if useXOnly {
            return withXOnlySpan { input32 in
                var xonlyPubkey = CollectionOfOne(XOnlyPubkey())
                var xonlyPubkeySpan = xonlyPubkey.mutableSpan
                return SECP256K1Context.shared.xonlyPubkeyParse(
                    pubkey: &xonlyPubkeySpan, input32: input32) != 0
            }
        } else {
            var pubkey = CollectionOfOne(Pubkey())
            var pubkeySpan = pubkey.mutableSpan
            return SECP256K1Context.shared.ecPubkeyParse(&pubkeySpan, from: data.span) != 0
        }
    }

    /// The uncompressed encoding; `nil` for a key made without checking that it's on the curve.
    package var uncompressedData: [UInt8]? {
        if data.count == Self.uncompressedLength { return data }
        return compressedToUncompressed(data)
    }

    /// The compressed encoding; `nil` for a key made without checking that it's on the curve.
    package var compressedData: [UInt8]? {
        if data.count == Self.compressedLength { return data }
        return uncompressedToCompressed(data)
    }

    /// A zero-copy view of the x-coordinate bytes.
    ///
    /// The slice shares `data`'s storage and keeps its indices (starting at 1). The X coordinate is bytes 1 to 32 of
    /// both the compressed and the uncompressed encoding.
    package var xOnlyData: ArraySlice<UInt8> { data[1...Self.xOnlyLength] }

    /// Passes the x-coordinate bytes as a span without copying them.
    package func withXOnlySpan<R>(_ body: (Span<UInt8>) -> R) -> R {
        body(data.span.extracting(1..<(1 + Self.xOnlyLength)))
    }

    package var xOnlyDataWithParity: (x: [UInt8], parity: Bool) {
        var pubkey = CollectionOfOne(Pubkey())
        var pubkeySpan = pubkey.mutableSpan
        guard SECP256K1Context.shared.ecPubkeyParse(&pubkeySpan, from: data.span) != 0 else {
            preconditionFailure()
        }

        var xonlyPubkey = CollectionOfOne(XOnlyPubkey())
        var xonlyPubkeySpan = xonlyPubkey.mutableSpan
        var parity = CollectionOfOne(Int32(-1))
        var paritySpan: MutableSpan<Int32>? = parity.mutableSpan
        guard
            SECP256K1Context.shared.xonlyPubkeyFromPubkey(
                xonlyPubkey: &xonlyPubkeySpan, pkParity: &paritySpan, pubkey: pubkey.span) != 0
        else {
            preconditionFailure()
        }

        var xOnlyPubkeyBytes = [UInt8](repeating: 0, count: PublicKey.xOnlyLength)
        var xOnlyPubkeyBytesSpan = xOnlyPubkeyBytes.mutableSpan
        guard
            SECP256K1Context.shared.xonlyPubkeySerialize(output32: &xOnlyPubkeyBytesSpan, pubkey: xonlyPubkey.span) != 0
        else {
            preconditionFailure()
        }

        return (
            x: xOnlyPubkeyBytes,
            parity: parity[0] == 1
        )
    }

    // MARK: - Verification

    /// Whether `signature` is a valid ECDSA signature of `message` by this key, with the message hashed with
    /// ``SHA256d``, as ``SecretKey/ecdsaSignature(for:)`` signs it.
    ///
    /// High S values are accepted, as Bitcoin's consensus rules do. Check ``ECDSASignature/isLowS`` where they
    /// aren't.
    public func isValidSignature(_ signature: ECDSASignature, for message: some Collection<UInt8>) -> Bool {
        signature.verify(hash: messageHash(message).span, publicKey: self)
    }

    /// Whether `signature` is a valid ECDSA signature of a 32-byte hash by this key; `false` for a hash of another
    /// length.
    public func isValidSignature(_ signature: ECDSASignature, forHash hash: some Collection<UInt8>) -> Bool {
        signature.verify(hash: Array(hash).span, publicKey: self)
    }

    package func isValidSignature(_ signature: ECDSASignature, forHash hash: Span<UInt8>) -> Bool {
        signature.verify(hash: hash, publicKey: self)
    }

    /// Whether `signature` is a valid BIP340 signature of `message` by this key's x-only key, with the message
    /// hashed with ``SHA256d``, as ``SecretKey/schnorrSignature(for:auxiliaryRandomness:)`` signs it.
    ///
    /// Only the X coordinate counts: the signature is checked against the key with this X coordinate and an even Y.
    public func isValidSignature(_ signature: SchnorrSignature, for message: some Collection<UInt8>) -> Bool {
        signature.verify(hash: messageHash(message).span, publicKey: self)
    }

    /// Whether `signature` is a valid BIP340 signature of a 32-byte hash by this key's x-only key; `false` for a
    /// hash of another length.
    public func isValidSignature(_ signature: SchnorrSignature, forHash hash: some Collection<UInt8>) -> Bool {
        signature.verify(hash: Array(hash).span, publicKey: self)
    }

    package func isValidSignature(_ signature: SchnorrSignature, forHash hash: Span<UInt8>) -> Bool {
        signature.verify(hash: hash, publicKey: self)
    }

    /// Whether `signature` signs `message` in Bitcoin's signed-message format and recovers to this key, in the same
    /// compressed or uncompressed form.
    public func isValidSignature(_ signature: RecoverableSignature, for message: some Collection<UInt8>) -> Bool {
        signature.verify(hash: RecoverableSignature.messageHash(message).span, publicKey: self)
    }

    /// Whether `signature` signs a 32-byte hash and recovers to this key, in the same compressed or uncompressed
    /// form; `false` for a hash of another length.
    public func isValidSignature(_ signature: RecoverableSignature, forHash hash: some Collection<UInt8>) -> Bool {
        signature.verify(hash: Array(hash).span, publicKey: self)
    }

    // MARK: - Coordinates and tweaking

    /// Whether the key's Y coordinate is even.
    ///
    /// BIP340 x-only keys stand for the point with an even Y coordinate, so a key whose Y is odd is negated to get its
    /// x-only key's point.
    public var hasEvenY: Bool {
        if data.count == PublicKey.compressedLength {
            data.first! == Self.pubkeySerializationTagEven
        } else {
            data.last! & 1 == 0 // we look at the least significant bit of the y coordinate
        }
    }

    /// Adds `tweak` times the generator point to this key, as BIP32 derives child public keys.
    ///
    /// The result is the public key of the secret key tweaked by the same value (``SecretKey/tweaked(by:)-(Collection<UInt8>)``), in
    /// compressed form.
    ///
    /// - Parameter tweak: A 32-byte big-endian number.
    /// - Returns: `nil` unless `tweak` is 32 bytes, below the curve order, and doesn't give the point at infinity.
    ///   BIP32 skips to the next index when this happens.
    public func tweaked(by tweak: some Collection<UInt8>) -> PublicKey? {
        tweaked(by: Array(tweak).span)
    }

    package func tweaked(by tweak: Span<UInt8>) -> PublicKey? {
        guard tweak.count == 32 else { return nil }
        var pubkey = CollectionOfOne(Pubkey())
        var pubkeySpan = pubkey.mutableSpan
        guard SECP256K1Context.shared.ecPubkeyParse(&pubkeySpan, from: data.span) != 0,
            SECP256K1Context.shared.ecPubkeyTweakAdd(pubkey: &pubkeySpan, tweak32: tweak) != 0
        else {
            return nil
        }

        var tweakedKey = [UInt8](repeating: 0, count: PublicKey.uncompressedLength)
        var outputLen = CollectionOfOne(tweakedKey.count)
        var tweakedKeySpan = tweakedKey.mutableSpan
        var outputLenSpan = outputLen.mutableSpan
        let result = SECP256K1Context.shared.ecPubkeySerialize(
            output: &tweakedKeySpan, outputlen: &outputLenSpan, pubkey: pubkey.span,
            flags: UInt32(SECP256K1_EC_COMPRESSED))
        assert(result != 0)
        assert(outputLen[0] == PublicKey.compressedLength)
        return PublicKey(Array(tweakedKey.prefix(outputLen[0])))
    }

    /// Tweaks this key's x-only key as BIP341 derives a taproot output key from an internal key: takes the point
    /// with this X coordinate and an even Y, then adds `tweak` times the generator point.
    ///
    /// The result, in compressed form, has the parity its Y coordinate happens to have; a taproot output uses its
    /// ``xOnlyRepresentation``, and a script path spend reveals the parity. It's the public key of the secret key
    /// tweaked by the same value (``SecretKey/xOnlyTweaked(by:)-(Collection<UInt8>)``).
    ///
    /// - Parameter tweak: A 32-byte big-endian number, normally a `TapTweak` tagged hash.
    /// - Returns: `nil` unless `tweak` is 32 bytes, below the curve order, and doesn't give the point at infinity.
    ///   For a tagged hash the chance is negligible.
    public func xOnlyTweaked(by tweak: some Collection<UInt8>) -> PublicKey? {
        xOnlyTweaked(by: Array(tweak).span)
    }

    package func xOnlyTweaked(by tweak: Span<UInt8>) -> PublicKey? {
        guard tweak.count == 32, let xonlyPubkey = parsedXOnly else { return nil }

        var pubkey = CollectionOfOne(Pubkey())
        var pubkeySpan = pubkey.mutableSpan
        guard
            SECP256K1Context.shared.xonlyPubkeyTweakAdd(
                outputPubkey: &pubkeySpan, internalPubkey: CollectionOfOne(xonlyPubkey).span, tweak32: tweak) != 0
        else {
            return nil
        }

        var pubkeyBytes = [UInt8](repeating: 0, count: PublicKey.uncompressedLength)
        var outputLen = CollectionOfOne(pubkeyBytes.count)
        var pubkeyBytesSpan = pubkeyBytes.mutableSpan
        var outputLenSpan = outputLen.mutableSpan

        let result = SECP256K1Context.shared.ecPubkeySerialize(
            output: &pubkeyBytesSpan, outputlen: &outputLenSpan, pubkey: pubkey.span,
            flags: UInt32(SECP256K1_EC_COMPRESSED))
        assert(result != 0)
        assert(outputLen[0] == PublicKey.compressedLength)

        return PublicKey(Array(pubkeyBytes.prefix(outputLen[0])))
    }

    /// This key's X coordinate parsed as a BIP340 x-only key, or `nil` if it isn't on the curve.
    private var parsedXOnly: XOnlyPubkey? {
        withXOnlySpan { input32 in
            var xonlyPubkey = CollectionOfOne(XOnlyPubkey())
            var xonlyPubkeySpan = xonlyPubkey.mutableSpan
            guard SECP256K1Context.shared.xonlyPubkeyParse(pubkey: &xonlyPubkeySpan, input32: input32) != 0 else {
                return nil
            }
            return xonlyPubkey[0]
        }
    }

    package func checkTweak(_ tweakData: [UInt8], outputKey: PublicKey) -> Bool {
        guard tweakData.count == 32, let xonlyPubkey = parsedXOnly else { return false }

        let parity = Int32(outputKey.hasEvenY ? 0 : 1)
        return outputKey.withXOnlySpan { tweakedPubkey32 in
            SECP256K1Context.shared.xonlyPubkeyTweakAddCheck(
                tweakedPubkey32: tweakedPubkey32, tweakedPkParity: parity,
                internalPubkey: CollectionOfOne(xonlyPubkey).span, tweak32: tweakData.span) != 0
        }
    }

    /// The length of the uncompressed encoding, in bytes.
    package static let uncompressedLength = 65
    /// The length of the compressed encoding, in bytes.
    package static let compressedLength = 33
    /// The length of an x-only key, in bytes.
    package static let xOnlyLength = 32

    private static let pubkeySerializationTagEven = UInt8(SECP256K1_TAG_PUBKEY_EVEN)
    private static let pubkeySerializationTagOdd = UInt8(SECP256K1_TAG_PUBKEY_ODD)
    private static let pubkeySerializationTagUncompressed = UInt8(SECP256K1_TAG_PUBKEY_UNCOMPRESSED)

}

private func compressedToUncompressed(_ pubkeyData: [UInt8]) -> [UInt8]? {
    var pubkey = CollectionOfOne(Pubkey())
    var pubkeySpan = pubkey.mutableSpan
    guard SECP256K1Context.shared.ecPubkeyParse(&pubkeySpan, from: pubkeyData.span) != 0 else {
        return nil
    }
    var uncompressedPubkeyBytes = [UInt8](repeating: 0, count: PublicKey.uncompressedLength)
    var length = CollectionOfOne(uncompressedPubkeyBytes.count)
    var uncompressedPubkeyBytesSpan = uncompressedPubkeyBytes.mutableSpan
    var lengthSpan = length.mutableSpan

    guard
        SECP256K1Context.shared.ecPubkeySerialize(
            output: &uncompressedPubkeyBytesSpan, outputlen: &lengthSpan, pubkey: pubkey.span,
            flags: UInt32(SECP256K1_EC_UNCOMPRESSED)) != 0
    else {
        preconditionFailure()
    }
    assert(length[0] == PublicKey.uncompressedLength)
    return uncompressedPubkeyBytes
}

private func uncompressedToCompressed(_ pubkeyData: [UInt8]) -> [UInt8]? {
    var pubkey = CollectionOfOne(Pubkey())
    var pubkeySpan = pubkey.mutableSpan
    guard SECP256K1Context.shared.ecPubkeyParse(&pubkeySpan, from: pubkeyData.span) != 0 else {
        return nil
    }
    var compressedPubkeyBytes = [UInt8](repeating: 0, count: PublicKey.uncompressedLength)
    var length = CollectionOfOne(compressedPubkeyBytes.count)
    var compressedPubkeyBytesSpan = compressedPubkeyBytes.mutableSpan
    var lengthSpan = length.mutableSpan

    guard
        SECP256K1Context.shared.ecPubkeySerialize(
            output: &compressedPubkeyBytesSpan, outputlen: &lengthSpan, pubkey: pubkey.span,
            flags: UInt32(SECP256K1_EC_COMPRESSED)) != 0
    else {
        preconditionFailure()
    }
    assert(length[0] == PublicKey.compressedLength)

    return Array(compressedPubkeyBytes.prefix(length[0]))
}
