import ArgumentParser
import Bitcoin
import Foundation

struct RecoverableSignMessage: ParsableCommand {
    @Option var secretKey: String
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let key = SecretKey(hex: secretKey) else {
            throw ValidationError("Invalid secret key")
        }
        let messageData = Array(message.utf8)
        // TODO: Sign the message data with the key. Use the recoverable public key method.
        // TODO: Output the result
    }
}
