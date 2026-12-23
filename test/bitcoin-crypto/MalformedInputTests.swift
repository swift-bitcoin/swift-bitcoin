import BitcoinCrypto
import Testing

/// Malformed or out-of-range input to the public API must be rejected (`nil`, `false` or a thrown error), never
/// trap. Each test covers a crash the API used to have.
struct MalformedInputTests {
    private let secretKey = SecretKey()
    private let hash = [UInt8](repeating: 0x2a, count: 32)
    /// Above the curve order, so neither a valid tweak nor a valid R or S.
    private let overOrder = [UInt8](repeating: 0xff, count: 32)

    // MARK: - ECDSA

    @Test func ecdsaRejectsBytesThatArentDER() {
        for count in [8, 9, 40, 72] {
            #expect(ECDSASignature([UInt8](repeating: 0, count: count)) == nil)
        }
    }

    @Test func ecdsaAcceptsLaxDERAndVerifiesIt() throws {
        let signature = secretKey.sign(hash: hash)
        // Lax DER, as in the blockchain before BIP66, allows garbage after the signature.
        let lax = try #require(ECDSASignature(signature.data + [0x00]))
        #expect(!lax.isEncodingValid)
        #expect(lax.isLowS)
        #expect(lax.verify(hash: hash, pubkey: secretKey.pubkey))
    }

    @Test func ecdsaRejectsCompactSignaturesThatDontParse() {
        #expect(ECDSASignature(overOrder + overOrder, format: .compact) == nil)
    }

    @Test func compactSignatureIsNotStrictDER() {
        let signature = secretKey.sign(hash: hash, signatureFormat: .compact)
        #expect(!signature.isEncodingValid)
        #expect(signature.verify(hash: hash, pubkey: secretKey.pubkey))
    }

    @Test func ecdsaVerificationRejectsHashesThatArent32Bytes() {
        let signature = secretKey.sign(hash: hash)
        let compact = secretKey.sign(hash: hash, signatureFormat: .compact)
        for count in [0, 31, 33] {
            let wrong = [UInt8](repeating: 0x2a, count: count)
            #expect(!signature.verify(hash: wrong, pubkey: secretKey.pubkey))
            #expect(!compact.verify(hash: wrong, pubkey: secretKey.pubkey))
        }
    }

    // MARK: - Schnorr

    @Test func schnorrVerificationRejectsHashesThatArent32Bytes() {
        let signature = secretKey.signSchnorr(hash: hash)
        #expect(!signature.verify(hash: [UInt8](repeating: 0x2a, count: 31), pubkey: secretKey.pubkey))
    }

    @Test func schnorrVerifiesWithAnUncompressedKey() throws {
        let signature = secretKey.signSchnorr(hash: hash)
        let uncompressedData = try #require(secretKey.pubkey.uncompressedData)
        let uncompressed = try #require(PublicKey(uncompressed: uncompressedData))
        #expect(signature.verify(hash: hash, pubkey: uncompressed))
    }

    // MARK: - Recoverable

    @Test func recoverableRejectsHeadersOutsideTheValidRange() throws {
        let signature = try #require(secretKey.signRecoverable("message"))
        let body = Array(signature.data.dropFirst())
        for header: UInt8 in [0, 26, 35, 0xff] {
            #expect(RecoverableSignature([header] + body) == nil)
        }
        #expect(RecoverableSignature(signature.data) == signature)
    }

    @Test func recoverableRejectsSignaturesThatDontParse() {
        #expect(RecoverableSignature([27] + overOrder + overOrder) == nil)
    }

    @Test func recoveryRejectsHashesThatArent32Bytes() {
        let signature = RecoverableSignature(hash: hash, secretKey: secretKey)
        let wrong = [UInt8](repeating: 0x2a, count: 31)
        #expect(signature.recoverPubkey(hash: wrong.span) == nil)
        #expect(!signature.verify(hash: wrong, pubkey: secretKey.pubkey))
        #expect(signature.recoverPubkey(hash: hash.span) == secretKey.pubkey)
    }

    // MARK: - Tweaks

    @Test func invalidTweaksReturnNil() {
        let pubkey = secretKey.pubkey
        for tweak in [overOrder, [UInt8](repeating: 1, count: 31), []] {
            #expect(secretKey.tweak(tweak) == nil)
            #expect(secretKey.tweakXOnly(tweak) == nil)
            #expect(pubkey.tweak(tweak) == nil)
            #expect(pubkey.tweakXOnly(tweak) == nil)
        }
    }

    @Test func tweakingByTheNegatedKeyGivesZero() throws {
        // n - k, which added to k gives zero: the one valid-looking tweak that BIP32 must skip.
        let order: [UInt8] = [
            0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfe,
            0xba, 0xae, 0xdc, 0xe6, 0xaf, 0x48, 0xa0, 0x3b, 0xbf, 0xd2, 0x5e, 0x8c, 0xd0, 0x36, 0x41, 0x41,
        ]
        var negated = [UInt8](repeating: 0, count: 32)
        var borrow = 0
        for i in (0..<32).reversed() {
            let difference = Int(order[i]) - Int(secretKey.data[i]) - borrow
            negated[i] = UInt8((difference + 256) % 256)
            borrow = difference < 0 ? 1 : 0
        }
        #expect(secretKey.tweak(negated) == nil)
        #expect(secretKey.pubkey.tweak(negated) == nil)
    }

    // MARK: - Public keys

    @Test func xOnlyViewOfAnUncompressedKeyIsItsXCoordinate() throws {
        let compressed = secretKey.pubkey
        let uncompressedData = try #require(compressed.uncompressedData)
        let uncompressed = try #require(PublicKey(uncompressed: uncompressedData))
        #expect(Array(uncompressed.xOnlyData) == Array(compressed.xOnlyData))
        #expect(uncompressed.check(useXOnly: true))
    }

    // MARK: - Bech32

    @Test func bech32EncodingRejectsValuesAbove31() {
        #expect(throws: Bech32Encoder.Error.invalidValue(32)) {
            try Bech32Encoder(.bech32).encode("bc", values: [0, 31, 32])
        }
    }

    // MARK: - Fuzzing

    /// Random bytes through every parser and the operations on what they accept. Deterministic, so a failure
    /// reproduces.
    @Test func randomBytesNeverTrap() throws {
        var random = SplitMix64(seed: 0x5eed)
        let pubkey = secretKey.pubkey
        for _ in 0..<3_000 {
            let bytes = (0..<Int.random(in: 0...80, using: &random)).map { _ in UInt8.random(in: 0...255, using: &random) }
            let derLike = [0x30] + bytes

            for candidate in [bytes, derLike] {
                if let signature = ECDSASignature(candidate) {
                    _ = signature.isLowS
                    _ = signature.isEncodingValid
                    _ = signature.verify(hash: hash, pubkey: pubkey)
                }
                if let signature = ECDSASignature(candidate, format: .compact) {
                    _ = signature.verify(hash: hash, pubkey: pubkey)
                }
                if let signature = RecoverableSignature(candidate) {
                    _ = signature.recoverPubkey(hash: hash.span)
                }
                if let signature = SchnorrSignature(candidate) {
                    _ = signature.verify(hash: hash, pubkey: pubkey)
                }
                if let key = PublicKey(candidate) {
                    _ = key.tweak(hash)
                    _ = key.tweakXOnly(hash)
                    _ = key.check(useXOnly: true)
                }
                _ = PublicKey(xOnly: candidate)
                _ = SecretKey(candidate)
                _ = Base58Decoder().decode(String(decoding: candidate, as: UTF8.self))
                _ = try? Bech32Decoder().decode(String(decoding: candidate, as: UTF8.self))
                _ = Base64.decode(String(decoding: candidate, as: UTF8.self))
            }
        }
    }
}

/// SplitMix64, so the fuzz test sees the same bytes on every run.
private struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
