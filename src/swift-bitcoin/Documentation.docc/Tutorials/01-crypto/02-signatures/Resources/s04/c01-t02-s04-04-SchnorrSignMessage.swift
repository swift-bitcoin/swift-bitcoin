import ArgumentParser
import Bitcoin
import Foundation

struct SchnorrSignMessage: ParsableCommand {
    @Option var secretKey: String
    @Option var tweak: String?
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let key = SecretKey(secretKey) else {
            throw ValidationError("Invalid secret key")
        }
        let tweakedKey: SecretKey
        if let tweak {
            let tweakData = Array(tweak.utf8)
            let tweakHash = [UInt8](Hash256.hash(data: tweakData))
            tweakedKey = key.tweakXOnly(tweakHash)
        } else {
            tweakedKey = key
        }
        guard let signature = tweakedKey.signSchnorr(message) else {
            throw ValidationError("Issue signing the message")
        }
        print("Schnorr signature: \(signature)")
    }
}
