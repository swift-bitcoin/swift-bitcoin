import ArgumentParser
import Bitcoin

struct SignMessage: ParsableCommand {
    @Option var secretKey: String
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let secretKeyBytes = try? Base16.decode(secretKey),
            let key = SecretKey(rawRepresentation: secretKeyBytes)
        else {
            throw ValidationError("Invalid secret key")
        }
        let signature = key.ecdsaSignature(for: message.utf8)
        print("ECDSA signature: \(signature)")
    }
}
