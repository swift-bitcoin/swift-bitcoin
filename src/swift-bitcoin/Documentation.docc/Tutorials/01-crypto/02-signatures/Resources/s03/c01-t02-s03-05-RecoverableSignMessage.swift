import ArgumentParser
import Bitcoin
import Foundation

struct RecoverableSignMessage: ParsableCommand {
    @Option var secretKey: String
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let key = SecretKey(secretKey) else {
            throw ValidationError("Invalid secret key")
        }
        let messageData = Array(message.utf8)
        let signature = RecoverableSignature(messageData: messageData, secretKey: key)
        print("Recoverable signature: \(signature)")
    }
}
