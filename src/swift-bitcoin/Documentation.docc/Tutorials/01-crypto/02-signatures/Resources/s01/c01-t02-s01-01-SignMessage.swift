import ArgumentParser
import Bitcoin

struct SignMessage: ParsableCommand {
    @Option var secretKey: String
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let key = SecretKey(hex: secretKey) else {
            throw ValidationError("Invalid secret key")
        }
        // TODO: Sign the message
        // TODO: Output the signature
    }
}
