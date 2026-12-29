import Crypto
import Foundation
import Testing

@testable import BitcoinCrypto

/// The review's appendix item: `RecoverableSignature.verify` was reported to return true whenever any key could
/// be recovered, without comparing it to the given key. The current implementation does compare; these tests
/// keep that behavior covered, as apps that call `verify` through `PublicKey.isValidSignature` depend on it.
struct RecoverableSignatureVerificationTests {
    @Test("A recoverable signature verifies only against its signer's key")
    func verifiesOnlySigner() throws {
        let signer = SecretKey()
        let other = SecretKey()
        let message = "I own this address".utf8

        let signature = signer.recoverableSignature(for: message)
        #expect(signer.publicKey.isValidSignature(signature, for: message))
        #expect(!other.publicKey.isValidSignature(signature, for: message))
        #expect(!other.publicKey.isValidSignature(signature, for: "Another".utf8))
    }

    @Test("Verification requires the same compressed or uncompressed form")
    func verifiesSameForm() throws {
        let signer = SecretKey()
        let message = "I own this address".utf8

        let compressed = signer.recoverableSignature(for: message)
        let uncompressed = signer.recoverableSignature(for: message, compressedPublicKey: false)

        #expect(signer.publicKey.isCompressed) // The default form here is compressed.
        #expect(signer.publicKey.isValidSignature(compressed, for: message))
        #expect(!signer.publicKey.isValidSignature(uncompressed, for: message))

        let uncompressedKey = try #require(PublicKey(x963Representation: signer.publicKey.x963Representation))
        #expect(uncompressedKey.isValidSignature(uncompressed, for: message))
        #expect(!uncompressedKey.isValidSignature(compressed, for: message))
    }
}
