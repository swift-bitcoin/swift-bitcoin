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
            #expect(ECDSASignature(derRepresentation: [UInt8](repeating: 0, count: count)) == nil)
        }
    }

    @Test func ecdsaAcceptsLaxDERAndVerifiesIt() throws {
        let signature = secretKey.ecdsaSignature(forHash: hash)
        // Lax DER, as in the blockchain before BIP66, allows garbage after the signature.
        let laxBytes = signature.derRepresentation + [0x00]
        let lax = try #require(ECDSASignature(derRepresentation: laxBytes))
        #expect(!lax.isStrictDER)
        #expect(lax.isLowS)
        #expect(lax.derRepresentation == laxBytes)
        #expect(secretKey.publicKey.isValidSignature(lax, forHash: hash))
    }

    @Test func ecdsaRejectsRawSignaturesThatDontParse() {
        #expect(ECDSASignature(rawRepresentation: overOrder + overOrder) == nil)
    }

    @Test func rawSignatureSerializesToStrictDER() throws {
        let signature = secretKey.ecdsaSignature(forHash: hash)
        let raw = try #require(ECDSASignature(rawRepresentation: signature.rawRepresentation))
        #expect(raw.isStrictDER)
        #expect(raw.derRepresentation == signature.derRepresentation)
        #expect(secretKey.publicKey.isValidSignature(raw, forHash: hash))
    }

    @Test func ecdsaVerificationRejectsHashesThatArent32Bytes() throws {
        let signature = secretKey.ecdsaSignature(forHash: hash)
        let raw = try #require(ECDSASignature(rawRepresentation: signature.rawRepresentation))
        for count in [0, 31, 33] {
            let wrong = [UInt8](repeating: 0x2a, count: count)
            #expect(!secretKey.publicKey.isValidSignature(signature, forHash: wrong))
            #expect(!secretKey.publicKey.isValidSignature(raw, forHash: wrong))
        }
    }

    // MARK: - Schnorr

    @Test func schnorrVerificationRejectsHashesThatArent32Bytes() {
        let signature = secretKey.schnorrSignature(forHash: hash)
        #expect(!secretKey.publicKey.isValidSignature(signature, forHash: [UInt8](repeating: 0x2a, count: 31)))
    }

    @Test func schnorrVerifiesWithAnUncompressedKey() throws {
        let signature = secretKey.schnorrSignature(forHash: hash)
        let uncompressed = try #require(PublicKey(x963Representation: secretKey.publicKey.x963Representation))
        #expect(uncompressed.isValidSignature(signature, forHash: hash))
    }

    // MARK: - Recoverable

    @Test func recoverableRejectsHeadersOutsideTheValidRange() throws {
        let signature = secretKey.recoverableSignature(for: "message".utf8)
        let body = Array(signature.rawRepresentation.dropFirst())
        for header: UInt8 in [0, 26, 35, 0xff] {
            #expect(RecoverableSignature(rawRepresentation: [header] + body) == nil)
        }
        #expect(RecoverableSignature(rawRepresentation: signature.rawRepresentation) == signature)
    }

    @Test func recoverableRejectsSignaturesThatDontParse() {
        #expect(RecoverableSignature(rawRepresentation: [27] + overOrder + overOrder) == nil)
    }

    @Test func recoveryRejectsHashesThatArent32Bytes() {
        let signature = secretKey.recoverableSignature(forHash: hash)
        let wrong = [UInt8](repeating: 0x2a, count: 31)
        #expect(signature.recoverPublicKey(forHash: wrong) == nil)
        #expect(!secretKey.publicKey.isValidSignature(signature, forHash: wrong))
        #expect(signature.recoverPublicKey(forHash: hash) == secretKey.publicKey)
    }

    // MARK: - Tweaks

    @Test func invalidTweaksReturnNil() {
        let publicKey = secretKey.publicKey
        for tweak in [overOrder, [UInt8](repeating: 1, count: 31), []] {
            #expect(secretKey.tweaked(by: tweak) == nil)
            #expect(secretKey.xOnlyTweaked(by: tweak) == nil)
            #expect(publicKey.tweaked(by: tweak) == nil)
            #expect(publicKey.xOnlyTweaked(by: tweak) == nil)
        }
    }

    @Test func tweakingByTheNegatedKeyGivesZero() throws {
        // n - k, which added to k gives zero: the one valid-looking tweak that BIP32 must skip.
        let order: [UInt8] = [
            0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfe,
            0xba, 0xae, 0xdc, 0xe6, 0xaf, 0x48, 0xa0, 0x3b, 0xbf, 0xd2, 0x5e, 0x8c, 0xd0, 0x36, 0x41, 0x41,
        ]
        let key = secretKey.rawRepresentation
        var negated = [UInt8](repeating: 0, count: 32)
        var borrow = 0
        for i in (0..<32).reversed() {
            let difference = Int(order[i]) - Int(key[i]) - borrow
            negated[i] = UInt8((difference + 256) % 256)
            borrow = difference < 0 ? 1 : 0
        }
        #expect(secretKey.tweaked(by: negated) == nil)
        #expect(secretKey.publicKey.tweaked(by: negated) == nil)
    }

    // MARK: - Public keys

    @Test func xOnlyViewOfAnUncompressedKeyIsItsXCoordinate() throws {
        let compressed = secretKey.publicKey
        let uncompressed = try #require(PublicKey(x963Representation: compressed.x963Representation))
        #expect(!uncompressed.isCompressed)
        #expect(uncompressed.xOnlyRepresentation == compressed.xOnlyRepresentation)
        #expect(uncompressed.check(useXOnly: true))
    }

    @Test func publicKeyEncodingsRoundTrip() throws {
        let publicKey = secretKey.publicKey
        #expect(publicKey.isCompressed)
        #expect(PublicKey(compressedRepresentation: publicKey.compressedRepresentation) == publicKey)
        #expect(PublicKey([UInt8](hex: publicKey.description)!) == publicKey)
        #expect(PublicKey(compressedRepresentation: publicKey.x963Representation) == nil)
        #expect(PublicKey(x963Representation: publicKey.compressedRepresentation) == nil)
        let xOnly = try #require(PublicKey(xOnlyRepresentation: publicKey.xOnlyRepresentation))
        #expect(xOnly.hasEvenY)
        #expect(xOnly == secretKey.xOnlyPublicKey)
    }

    // MARK: - Bech32

    @Test func bech32EncodingRejectsValuesAbove31() {
        #expect(throws: Bech32.Error.invalidValue(32)) {
            try Bech32.encode(humanReadablePart: "bc", values: [0, 31, 32], variant: .bech32)
        }
    }

    // MARK: - Fuzzing

    /// Random bytes through every parser and the operations on what they accept. Deterministic, so a failure
    /// reproduces.
    @Test func randomBytesNeverTrap() throws {
        var random = SplitMix64(seed: 0x5eed)
        let publicKey = secretKey.publicKey
        for _ in 0..<3_000 {
            let bytes = (0..<Int.random(in: 0...80, using: &random)).map { _ in
                UInt8.random(in: 0...255, using: &random)
            }
            let derLike = [0x30] + bytes

            for candidate in [bytes, derLike] {
                if let signature = ECDSASignature(derRepresentation: candidate) {
                    _ = signature.isLowS
                    _ = signature.isStrictDER
                    _ = signature.rawRepresentation
                    _ = publicKey.isValidSignature(signature, forHash: hash)
                }
                if let signature = ECDSASignature(rawRepresentation: candidate) {
                    _ = signature.derRepresentation
                    _ = publicKey.isValidSignature(signature, forHash: hash)
                }
                if let signature = RecoverableSignature(rawRepresentation: candidate) {
                    _ = signature.recoverPublicKey(forHash: hash)
                }
                if let signature = SchnorrSignature(rawRepresentation: candidate) {
                    _ = publicKey.isValidSignature(signature, forHash: hash)
                }
                for key in [
                    PublicKey(compressedRepresentation: candidate), PublicKey(x963Representation: candidate),
                    PublicKey(xOnlyRepresentation: candidate),
                ].compactMap(\.self) {
                    _ = key.tweaked(by: hash)
                    _ = key.xOnlyTweaked(by: hash)
                    _ = key.check(useXOnly: true)
                    _ = key.x963Representation
                }
                _ = SecretKey(rawRepresentation: candidate)
                _ = try? Base58.decode(String(decoding: candidate, as: UTF8.self))
                _ = try? Bech32.decode(String(decoding: candidate, as: UTF8.self))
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
