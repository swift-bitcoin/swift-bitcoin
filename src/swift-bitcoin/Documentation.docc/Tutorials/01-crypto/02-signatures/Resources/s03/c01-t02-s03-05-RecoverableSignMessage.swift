import ArgumentParser
import Bitcoin

struct RecoverableSignMessage: ParsableCommand {
    @Option var secretKey: String
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let secretKeyBytes = try? Base16.decode(secretKey),
            let key = SecretKey(rawRepresentation: secretKeyBytes)
        else {
            throw ValidationError("Invalid secret key")
        }
        let messageData = Array(message.utf8)
        let signature = key.recoverableSignature(for: messageData)
        print("Recoverable signature: \(signature.base64EncodedString())")
    }
}
