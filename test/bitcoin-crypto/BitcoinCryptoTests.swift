import BitcoinCrypto
import Crypto
import Testing

struct BitcoinCryptoTests {
    @Test func basics() async throws {
        let secretKey = SecretKey()

        let pubkey = secretKey.publicKey
        #expect(pubkey == secretKey.publicKey)

        let pubkeyCopy = PublicKey(secretKey)
        #expect(pubkey == pubkeyCopy)

        let message = "Hello, Bitcoin!".utf8
        let sig = secretKey.schnorrSignature(for: message)
        #expect(pubkey.isValidSignature(sig, for: message))

        // ECDSA signature
        let sigECDSA = secretKey.ecdsaSignature(for: message)
        #expect(pubkey.isValidSignature(sigECDSA, for: message))
    }

    @Test func ecdsaSignaturesUseLowR() throws {
        let secretKey = SecretKey()
        let pubkey = secretKey.publicKey

        for i in 0..<32 {
            var hash = [UInt8](repeating: 0, count: 32)
            hash[hash.count - 1] = UInt8(i)

            let sig = secretKey.ecdsaSignature(forHash: hash)
            #expect(sig.derRepresentation.count <= 70)
            #expect(sig.isLowS)
            #expect(sig.isStrictDER)
            #expect(pubkey.isValidSignature(sig, forHash: hash))
        }
    }

    @Test func deserialization() async throws {
        let secretKey = try #require(
            SecretKey(rawRepresentation: [
                0x49, 0xc3, 0xa4, 0x4b, 0xf0, 0xe2, 0xb8, 0x1e, 0x4a, 0x74, 0x11, 0x02, 0xb4, 0x08, 0xe3, 0x11, 0x70,
                0x2c, 0x7e, 0x3b, 0xe0, 0x21, 0x5c, 0xa2, 0xc4, 0x66, 0xb3, 0xb5, 0x4d, 0x9c, 0x54, 0x63,
            ]))

        let pubkey = try #require(
            PublicKey(compressedRepresentation: [
                0x02, 0xc8, 0xd2, 0x1f, 0x79, 0x52, 0x9d, 0xee, 0xaa, 0x27, 0x69, 0x19, 0x8d, 0x3d, 0xf6, 0x20, 0x9a,
                0x06, 0x4c, 0x99, 0x15, 0xae, 0x55, 0x7f, 0x7a, 0x9d, 0x01, 0xd7, 0x24, 0x59, 0x0d, 0x63, 0x34,
            ]))
        #expect(pubkey == secretKey.publicKey)

        let pubkeyCopy = PublicKey(secretKey)
        #expect(pubkey == pubkeyCopy)

        let message = "Hello, Bitcoin!".utf8
        let sig = try #require(
            SchnorrSignature(
                [UInt8](
                    hex:
                        "c211fc6a0d3b89170af26e1bfcc511de813a01e855b862788e1fa576280a7abc202f1bc1535dc51c54ecbae48dcc9b5752ffa4a8852f7d81aafb695f5efd8876"
                )!
            ))

        #expect(pubkey.isValidSignature(sig, for: message))

        let sigCopy = secretKey.schnorrSignature(for: message)
        #expect(sig == sigCopy)

        // ECDSA signature
        let sigECDSA = try #require(
            ECDSASignature(
                rawRepresentation: [UInt8](
                    hex:
                        "151756497fb7ad7b910341814aed135e5835b8fa3c6b63132cb36f4b453bdc3c61defc72d99ef44170bd130ef66a9ef4122c96e623d20bff79d0b740c29af2af"
                )!))
        #expect(pubkey.isValidSignature(sigECDSA, for: message))

        let sigECDSACopy = secretKey.ecdsaSignature(for: message)
        #expect(sigECDSA.rawRepresentation == sigECDSACopy.rawRepresentation)
        #expect(sigECDSA.derRepresentation == sigECDSACopy.derRepresentation)
    }

    @Test func serializationRoundTrips() async throws {
        let secretKey = SecretKey()
        let secretKey2 = try #require(SecretKey([UInt8](hex: secretKey.rawRepresentation.hex)!))
        #expect(secretKey == secretKey2)
        let secretKey3 = try #require(SecretKey(rawRepresentation: secretKey.rawRepresentation))
        #expect(secretKey == secretKey3)
        #expect(secretKey.description == "SecretKey(redacted)")

        let pubkey = secretKey.publicKey
        let pubkey2 = try #require(PublicKey([UInt8](hex: pubkey.description)!))
        #expect(pubkey == pubkey2)

        let ecdsa = secretKey.ecdsaSignature(forHash: [UInt8](repeating: 1, count: 32))
        #expect(
            ECDSASignature(derRepresentation: [UInt8](hex: ecdsa.description)!)?.derRepresentation
                == ecdsa.derRepresentation)
        #expect(
            ECDSASignature(derRepresentation: ecdsa.derRepresentation)?.rawRepresentation == ecdsa.rawRepresentation)

        let schnorr = secretKey.schnorrSignature(forHash: [UInt8](repeating: 1, count: 32))
        #expect(SchnorrSignature([UInt8](hex: schnorr.description)!) == schnorr)

        let recoverable = secretKey.recoverableSignature(for: "Hello".utf8)
        #expect(RecoverableSignature([UInt8](hex: recoverable.description)!) == recoverable)
        #expect(RecoverableSignature(base64Encoded: recoverable.base64EncodedString()) == recoverable)
    }

    @Test func schnorr() throws {
        let secretKey = SecretKey()

        let message = "Hello, Bitcoin!".utf8
        let sig = secretKey.schnorrSignature(for: message)

        let pubkey = secretKey.publicKey
        #expect(pubkey.isValidSignature(sig, for: message))

        // Tweak
        let tweak = Array(SHA256d.hash(data: Array("I am Satoshi.".utf8)))
        let tweakedSecretKey = try #require(secretKey.xOnlyTweaked(by: tweak))
        let sig2 = tweakedSecretKey.schnorrSignature(for: message)

        let tweakedPubkey = try #require(pubkey.xOnlyTweaked(by: tweak))
        #expect(tweakedPubkey == tweakedSecretKey.publicKey)
        #expect(tweakedPubkey.isValidSignature(sig2, for: message))
        #expect(!pubkey.isValidSignature(sig2, for: message))
    }

    @Test(
        "An x-only key that is not on the curve is rejected",
        arguments: [
            // BIP340 test vector 5: not on the curve.
            [UInt8](hex: "eefdea4cdb677750a420fee807eacf21eb9898ae79b9768766e4faa04a2d4a34")!,
            // BIP340 test vector 14: exceeds the field size.
            [UInt8](hex: "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc30")!,
        ])
    func xOnlyOffCurve(_ data: [UInt8]) {
        for hasEvenY in [true, false] {
            #expect(PublicKey(xOnly: data, hasEvenY: hasEvenY) == nil)
            #expect(PublicKey(xOnly: data.span, hasEvenY: hasEvenY) == nil)
        }
    }

    @Test func xOnlyOnCurve() throws {
        let xOnly = SecretKey().publicKey.xOnlyRepresentation
        for hasEvenY in [true, false] {
            let key = try #require(PublicKey(xOnlyRepresentation: xOnly, hasEvenY: hasEvenY))
            #expect(key.xOnlyRepresentation == xOnly)
            #expect(key.hasEvenY == hasEvenY)
            #expect(PublicKey(xOnly: xOnly.span, hasEvenY: hasEvenY) == key)
        }
        #expect(PublicKey(xOnly: xOnly + [0]) == nil)
        #expect(PublicKey(xOnly: Array(xOnly.dropLast())) == nil)
    }

    @Test func recoverable() throws {
        let secretKey = SecretKey()

        let message = "Hello, Bitcoin!".utf8
        let sig = secretKey.recoverableSignature(for: message)

        let recovered = try #require(sig.recoverPublicKey(for: message))
        #expect(recovered == secretKey.publicKey)
        #expect(recovered.isValidSignature(sig, for: message))

        let otherKey = SecretKey().publicKey
        #expect(!otherKey.isValidSignature(sig, for: message))

        // Recovery header commits to compressed/uncompressed form.
        let uncompressedSig = secretKey.recoverableSignature(for: message, compressedPublicKey: false)
        let recoveredUncompressed = try #require(uncompressedSig.recoverPublicKey(for: message))
        #expect(!recoveredUncompressed.isCompressed)
        #expect(recoveredUncompressed.isValidSignature(uncompressedSig, for: message))
        #expect(!secretKey.publicKey.isValidSignature(uncompressedSig, for: message))
    }

    @Test func secretKeyDeserialization() async throws {
        let hex = "49c3a44bf0e2b81e4a741102b408e311702c7e3be0215ca2c466b3b54d9c5463"
        let secretKey = try #require(SecretKey([UInt8](hex: hex)!))

        let hex2 = secretKey.rawRepresentation.hex
        #expect(hex2 == hex)

        let secretKey2 = try #require(SecretKey([UInt8](hex: hex)!))
        #expect(secretKey == secretKey2)
    }
}
