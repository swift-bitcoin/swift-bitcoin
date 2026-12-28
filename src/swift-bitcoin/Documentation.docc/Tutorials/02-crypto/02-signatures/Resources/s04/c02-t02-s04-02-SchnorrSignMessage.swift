import ArgumentParser
import Bitcoin

struct SchnorrSignMessage: ParsableCommand {
    @Option var secretKey: String
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let secretKeyBytes = try? Base16.decode(secretKey),
            let key = SecretKey(rawRepresentation: secretKeyBytes)
        else {
            throw ValidationError("Invalid secret key")
        }
        // TODO: Tweak key
        let signature = key.schnorrSignature(for: message.utf8)
        print("Schnorr signature: \(signature)")
    }
}
