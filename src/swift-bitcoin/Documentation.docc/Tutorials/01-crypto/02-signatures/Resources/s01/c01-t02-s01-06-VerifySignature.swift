import ArgumentParser
import Bitcoin

struct VerifySignature: ParsableCommand {
    @Option var publicKey: String
    @Argument var signature: String
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let pubkey = PublicKey(hex: publicKey) else {
            throw ValidationError("Invalid public key")
        }
        guard let signature = ECDSASignature(hex: signature) else {
            throw ValidationError("Invalid ECDSA signature")
        }
        let result = pubkey.isValidSignature(signature, for: message.utf8)
        print(result ? "Signature is valid" : "Signature is invalid")
    }
}
