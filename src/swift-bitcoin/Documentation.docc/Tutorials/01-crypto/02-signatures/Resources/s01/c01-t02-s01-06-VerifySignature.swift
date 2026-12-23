import ArgumentParser
import Bitcoin

struct VerifySignature: ParsableCommand {
    @Option var publicKey: String
    @Argument var signature: String
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let publicKeyBytes = try? Base16.decode(publicKey),
            let pubkey = PublicKey(compressedRepresentation: publicKeyBytes)
        else {
            throw ValidationError("Invalid public key")
        }
        guard let signatureBytes = try? Base16.decode(signature),
            let signature = ECDSASignature(derRepresentation: signatureBytes)
        else {
            throw ValidationError("Invalid ECDSA signature")
        }
        let result = pubkey.isValidSignature(signature, for: message.utf8)
        print(result ? "Signature is valid" : "Signature is invalid")
    }
}
