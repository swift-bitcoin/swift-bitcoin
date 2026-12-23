import ArgumentParser
import Bitcoin

struct VerifySchnorrSignature: ParsableCommand {
    @Option var publicKey: String
    @Argument var signature: String
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let pubkey = PublicKey(hex: publicKey) else {
            throw ValidationError("Invalid public key")
        }
        guard let signature = SchnorrSignature(hex: signature) else {
            throw ValidationError("Invalid Schnorr signature")
        }
        let result = pubkey.isValidSignature(signature, for: message.utf8)
        print(result ? "Signature is valid" : "Signature is invalid")
    }
}
