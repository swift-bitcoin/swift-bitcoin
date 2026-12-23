import CSECP256K1

/// Elliptic curve SECP256K1 public key.
public struct PublicKey: Equatable, Hashable, Sendable, CustomStringConvertible {
    /// Derives a public key from a secret key.
    /// - Parameters:
    ///   - secretKey: The secret key.
    ///   - requireEvenY: Gets the internal (x-only) public key for the specified secret key.
    ///
    ///   Requires global signing context to be initialized.
    public init(_ secretKey: SecretKey, requireEvenY: Bool = false) {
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

    public init?(_ hex: String) {
        guard let data = [UInt8](hex: hex) else {
            return nil
        }
        self.init(data)
    }

    /// Creates a public key from an x-only key (BIP340), with the given parity for its Y coordinate.
    ///
    /// Returns `nil` unless `data` is 32 bytes and the X coordinate of a point on the curve.
    public init?(xOnly data: [UInt8], hasEvenY: Bool = true) {
        self.init(xOnly: data.span, hasEvenY: hasEvenY)
    }

    /// Creates a public key from an x-only key (BIP340), with the given parity for its Y coordinate.
    ///
    /// Returns `nil` unless `data` is 32 bytes and the X coordinate of a point on the curve.
    public init?(xOnly data: Span<UInt8>, hasEvenY: Bool = true) {
        guard data.count == PublicKey.xOnlyLength else {
            return nil
        }
        self.data = [hasEvenY ? Self.pubkeySerializationTagEven : Self.pubkeySerializationTagOdd] + [UInt8](data.bytes)
        guard check(useXOnly: true) else { return nil }
    }

    /// BIP143: Checks that the public key is compressed.
    public init?(compressed data: [UInt8]) {
        self.init(compressed: data, skipCheck: false)
    }

    public init?(compressed data: Span<UInt8>) {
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

    /// Used mainly for Satoshi's hard-coded key (genesis block).
    /// Checks that the public key is uncompressed.
    public init?(uncompressed data: [UInt8]) {
        self.init(uncompressed: data, skipCheck: false)
    }

    public init?(uncompressed data: Span<UInt8>) {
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

    /// The input is checked as either compressed or uncompressed public key encoding.
    public init?(_ data: [UInt8]) {
        self.init(data, skipCheck: false)
    }

    public init?(_ data: Span<UInt8>) {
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

    public let data: [UInt8]

    public var description: String {
        data.hex
    }

    /// Checks this public key's validity by parsing it and thus verifying that it represents a point on the elliptic curve.
    ///
    /// - Parameter useXOnly: Uses the x-only version of the internal parser.
    /// - Returns: Whether the key is valid after running the check.
    public func check(useXOnly: Bool = false) -> Bool {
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

    /// If internal compressed data does not represent a point on the curve, this will return nil.
    public var uncompressedData: [UInt8]? {
        if data.count == Self.uncompressedLength { return data }
        return compressedToUncompressed(data)
    }

    /// If internal compressed data does not represent a point on the curve, this will return nil.
    public var compressedData: [UInt8]? {
        if data.count == Self.compressedLength { return data }
        return uncompressedToCompressed(data)
    }

    /// A zero-copy view of the x-coordinate bytes.
    ///
    /// The slice shares `data`'s storage and keeps its indices (starting at 1). The X coordinate is bytes 1 to 32 of
    /// both the compressed and the uncompressed encoding.
    public var xOnlyData: ArraySlice<UInt8> { data[1...Self.xOnlyLength] }

    /// Passes the x-coordinate bytes as a span without copying them.
    public func withXOnlySpan<R>(_ body: (Span<UInt8>) -> R) -> R {
        body(data.span.extracting(1..<(1 + Self.xOnlyLength)))
    }

    public var xOnlyDataWithParity: (x: [UInt8], parity: Bool) {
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

    public func matches(_ secretKey: SecretKey) -> Bool {
        self == PublicKey(secretKey)
    }

    public func verify(_ sig: ECDSASignature, for message: String) -> Bool {
        sig.verify(message: message, pubkey: self)
    }

    public func verify(_ sig: SchnorrSignature, for message: String) -> Bool {
        sig.verify(message: message, pubkey: self)
    }

    public func verify(_ sig: RecoverableSignature, for message: String) -> Bool {
        sig.verify(message: message, pubkey: self)
    }

    public var hasEvenY: Bool {
        if data.count == PublicKey.compressedLength {
            data.first! == Self.pubkeySerializationTagEven
        } else {
            data.last! & 1 == 0 // we look at the least significant bit of the y coordinate
        }
    }

    public var hasOddY: Bool {
        if data.count == PublicKey.compressedLength {
            data.first! == Self.pubkeySerializationTagOdd
        } else {
            data.last! & 1 == 1
        }
    }

    /// BIP32: Used to derive public keys.
    ///
    /// Returns `nil` unless `tweak` is 32 bytes and a valid tweak for this key: a number below the curve order whose
    /// point, added to this key, isn't the point at infinity. BIP32 skips to the next index when this happens.
    public func tweak(_ tweak: [UInt8]) -> PublicKey? {
        self.tweak(tweak.span)
    }

    public func tweak(_ tweak: Span<UInt8>) -> PublicKey? {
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

    /// Internal key is an x-only public key.
    ///
    /// Returns `nil` unless `tweak` is 32 bytes and a valid tweak for this key's x-only key (BIP341). The chance of
    /// a tagged hash not being one is negligible.
    public func tweakXOnly(_ tweak: [UInt8]) -> PublicKey? {
        self.tweakXOnly(tweak.span)
    }

    public func tweakXOnly(_ tweak: Span<UInt8>) -> PublicKey? {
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

        let parity = Int32(outputKey.hasOddY ? 1 : 0)
        return outputKey.withXOnlySpan { tweakedPubkey32 in
            SECP256K1Context.shared.xonlyPubkeyTweakAddCheck(
                tweakedPubkey32: tweakedPubkey32, tweakedPkParity: parity,
                internalPubkey: CollectionOfOne(xonlyPubkey).span, tweak32: tweakData.span) != 0
        }
    }

    public static let uncompressedLength = 65
    public static let compressedLength = 33
    public static let xOnlyLength = 32

    public static let pubkeySerializationTagEven = UInt8(SECP256K1_TAG_PUBKEY_EVEN)
    public static let pubkeySerializationTagOdd = UInt8(SECP256K1_TAG_PUBKEY_ODD)
    public static let pubkeySerializationTagUncompressed = UInt8(SECP256K1_TAG_PUBKEY_UNCOMPRESSED)

    public static let satoshi = PublicKey(uncompressed: [
        0x04, 0x67, 0x8a, 0xfd, 0xb0, 0xfe, 0x55, 0x48, 0x27, 0x19, 0x67, 0xf1, 0xa6, 0x71, 0x30, 0xb7, 0x10, 0x5c,
        0xd6, 0xa8, 0x28, 0xe0, 0x39, 0x09, 0xa6, 0x79, 0x62, 0xe0, 0xea, 0x1f, 0x61, 0xde, 0xb6, 0x49, 0xf6, 0xbc,
        0x3f, 0x4c, 0xef, 0x38, 0xc4, 0xf3, 0x55, 0x04, 0xe5, 0x1e, 0xc1, 0x12, 0xde, 0x5c, 0x38, 0x4d, 0xf7, 0xba,
        0x0b, 0x8d, 0x57, 0x8a, 0x4c, 0x70, 0x2b, 0x6b, 0xf1, 0x1d, 0x5f,
    ])!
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
