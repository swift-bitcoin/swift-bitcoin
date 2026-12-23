import BitcoinCrypto
import Crypto
import Testing

struct BitcoinCryptoTests {
    @Test func basics() async throws {
        let secretKey = SecretKey()

        let pubkey = secretKey.pubkey
        #expect(pubkey == secretKey.pubkey)

        let pubkeyCopy = PublicKey(secretKey)
        #expect(pubkey == pubkeyCopy)

        let message = "Hello, Bitcoin!"
        let sig = try #require(secretKey.signSchnorr(message))

        let isSignatureValid = pubkey.verify(sig, for: message)
        #expect(isSignatureValid)

        // ECDSA signature
        let sigECDSA = try #require(secretKey.sign(message, signatureFormat: .compact))

        let isECDSASignatureValid = sigECDSA.verify(message: message, pubkey: pubkey)
        #expect(isECDSASignatureValid)
    }

    @Test func ecdsaSignaturesUseLowR() throws {
        let secretKey = SecretKey()
        let pubkey = secretKey.pubkey

        for i in 0..<32 {
            var hash = [UInt8](repeating: 0, count: 32)
            hash[hash.count - 1] = UInt8(i)

            let sig = ECDSASignature(hash: hash, secretKey: secretKey)
            #expect(sig.data.count <= 70)
            #expect(sig.isLowS)
            #expect(sig.verify(hash: hash, pubkey: pubkey))
        }
    }

    @Test func deserialization() async throws {
        let secretKey = try #require(
            SecretKey([
                0x49, 0xc3, 0xa4, 0x4b, 0xf0, 0xe2, 0xb8, 0x1e, 0x4a, 0x74, 0x11, 0x02, 0xb4, 0x08, 0xe3, 0x11, 0x70,
                0x2c, 0x7e, 0x3b, 0xe0, 0x21, 0x5c, 0xa2, 0xc4, 0x66, 0xb3, 0xb5, 0x4d, 0x9c, 0x54, 0x63,
            ]))

        let pubkey = try #require(
            PublicKey([
                0x02, 0xc8, 0xd2, 0x1f, 0x79, 0x52, 0x9d, 0xee, 0xaa, 0x27, 0x69, 0x19, 0x8d, 0x3d, 0xf6, 0x20, 0x9a,
                0x06, 0x4c, 0x99, 0x15, 0xae, 0x55, 0x7f, 0x7a, 0x9d, 0x01, 0xd7, 0x24, 0x59, 0x0d, 0x63, 0x34,
            ]))
        #expect(pubkey == secretKey.pubkey)

        let pubkeyCopy = PublicKey(secretKey)
        #expect(pubkey == pubkeyCopy)

        let message = "Hello, Bitcoin!"
        let sig = try #require(
            SchnorrSignature(
                "c211fc6a0d3b89170af26e1bfcc511de813a01e855b862788e1fa576280a7abc202f1bc1535dc51c54ecbae48dcc9b5752ffa4a8852f7d81aafb695f5efd8876"
            ))

        let isSignatureValid = pubkey.verify(sig, for: message)
        #expect(isSignatureValid)

        let sigCopy = try #require(secretKey.signSchnorr(message))
        #expect(sig == sigCopy)

        // ECDSA signature
        let sigECDSA = try #require(
            ECDSASignature(
                "151756497fb7ad7b910341814aed135e5835b8fa3c6b63132cb36f4b453bdc3c61defc72d99ef44170bd130ef66a9ef4122c96e623d20bff79d0b740c29af2af",
                format: .compact))

        let isECDSASignatureValid = sigECDSA.verify(message: message, pubkey: pubkey)
        #expect(isECDSASignatureValid)

        let sigECDSACopy = try #require(secretKey.sign(message, signatureFormat: .compact))
        #expect(sigECDSA == sigECDSACopy)
    }

    @Test func serializationRoundTrips() async throws {
        let secretKey = SecretKey()
        let secretKey2 = try #require(SecretKey(secretKey.description))
        #expect(secretKey == secretKey2)

        let pubkey = secretKey.pubkey
        let pubkey2 = try #require(PublicKey(pubkey.description))
        #expect(pubkey == pubkey2)
    }

    @Test func schnorr() throws {
        let secretKey = SecretKey()

        let message = "Hello, Bitcoin!"
        let sig = try #require(secretKey.signSchnorr(message))

        let pubkey = secretKey.pubkey
        #expect(pubkey == secretKey.pubkey)
        let valid = pubkey.verify(sig, for: message)
        #expect(valid)

        // Tweak
        let tweak = Array(SHA256d.hash(bytes: Array("I am Satoshi.".utf8).span.bytes))
        let tweakedSecretKey = try #require(secretKey.tweakXOnly(tweak))
        let sig2 = try #require(tweakedSecretKey.signSchnorr(message))

        let tweakedPubkey = try #require(pubkey.tweakXOnly(tweak))
        let valid2 = tweakedPubkey.verify(sig2, for: message)
        #expect(valid2)

        let valid3 = pubkey.verify(sig2, for: message)
        #expect(!valid3)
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
        let xOnly = [UInt8](SecretKey().pubkey.xOnlyData)
        for hasEvenY in [true, false] {
            let key = try #require(PublicKey(xOnly: xOnly, hasEvenY: hasEvenY))
            #expect(key.xOnlyData.elementsEqual(xOnly))
            #expect(key.hasEvenY == hasEvenY)
            #expect(PublicKey(xOnly: xOnly.span, hasEvenY: hasEvenY) == key)
        }
        #expect(PublicKey(xOnly: xOnly + [0]) == nil)
        #expect(PublicKey(xOnly: Array(xOnly.dropLast())) == nil)
    }

    @Test func recoverable() throws {
        let secretKey = SecretKey()

        let message = "Hello, Bitcoin!"
        let sig = try #require(secretKey.signRecoverable(message))

        let recovered = try #require(sig.recoverPubkey(from: message))
        #expect(recovered == secretKey.pubkey)

        let valid = recovered.verify(sig, for: message)
        #expect(valid)

        let pubkey = secretKey.pubkey
        #expect(pubkey == recovered)

        let otherKey = SecretKey().pubkey
        #expect(!sig.verify(message: message, pubkey: otherKey))
        #expect(!otherKey.verify(sig, for: message))

        // Recovery header commits to compressed/uncompressed form.
        let uncompressedSig = try #require(secretKey.signRecoverable(message, recoverCompressedKeys: false))
        let recoveredUncompressed = try #require(uncompressedSig.recoverPubkey(from: message))
        #expect(recoveredUncompressed.data.count == PublicKey.uncompressedLength)
        #expect(uncompressedSig.verify(message: message, pubkey: recoveredUncompressed))
        #expect(!uncompressedSig.verify(message: message, pubkey: secretKey.pubkey))
    }

    @Test func secretKeyDeserialization() async throws {
        let hex = "49c3a44bf0e2b81e4a741102b408e311702c7e3be0215ca2c466b3b54d9c5463"
        let secretKey = try #require(SecretKey(hex))

        let hex2 = secretKey.description
        #expect(hex2 == hex)

        let secretKey2 = try #require(SecretKey(hex))
        #expect(secretKey == secretKey2)
    }
}
