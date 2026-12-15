import ArgumentParser
import Bitcoin

struct HashMessage: ParsableCommand {
    @Argument var message: String

    func run() throws(ValidationError) {
        let messageData = Array(message.utf8)
        let hash = Hash256.hash(data: messageData)
        print("Hash-256 Digest: \(hash)")
    }
}
