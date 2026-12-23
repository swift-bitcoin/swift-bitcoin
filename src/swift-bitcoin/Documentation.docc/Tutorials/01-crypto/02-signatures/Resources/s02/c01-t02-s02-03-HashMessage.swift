import ArgumentParser
import Bitcoin

struct HashMessage: ParsableCommand {
    @Argument var message: String

    func run() throws(ValidationError) {
        let messageData = Array(message.utf8)
        let hash = SHA256d.hash(data: messageData)
        print("SHA256d digest: \(Base16.encode(hash))")
    }
}
