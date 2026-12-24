import ArgumentParser
import Bitcoin

struct VerifySchnorrSignature: ParsableCommand {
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
            let signature = SchnorrSignature(rawRepresentation: signatureBytes)
        else {
            throw ValidationError("Invalid Schnorr signature")
        }
        // TODO: Verify Schnorr signature with public key
        // TODO: Output result
    }
}
