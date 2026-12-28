import ArgumentParser
import Bitcoin

struct HashMessage: ParsableCommand {
    @Argument var message: String

    func run() throws(ValidationError) {
        let messageData = Array(message.utf8)
        // TODO: Hash the message data and display result
    }
}
