import ArgumentParser
import BitcoinCrypto
import BitcoinWallet
import Foundation

/// Signs a message with a private key. The signature is encoded in Base64 format.
struct MessageSign: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Signs a message with a private key.The signature is encoded in Base64 format."
    )

    @Argument(help: "The secret key in WIF format.")
    var secretKey: String

    @Argument(help: "The message to sign.")
    var message: String

    mutating func run() throws {
        let secretKeyWIF = secretKey
        guard let wif = SecretKey.WIF(secretKeyWIF) else {
            throw ValidationError("Invalid WIF-encoded secret key: secretKey")
        }
        let sig = wif.secretKey.recoverableSignature(for: message.utf8, compressedPublicKey: wif.isCompressed)
        print(sig.base64EncodedString())
        destroyECCSigningContext()
    }
}
