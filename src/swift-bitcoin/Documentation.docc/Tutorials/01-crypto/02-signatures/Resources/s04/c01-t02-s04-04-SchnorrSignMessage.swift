import ArgumentParser
import Bitcoin
import Foundation

struct SchnorrSignMessage: ParsableCommand {
    @Option var secretKey: String
    @Option var tweak: String?
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let key = SecretKey(hex: secretKey) else {
            throw ValidationError("Invalid secret key")
        }
        let tweakedKey: SecretKey
        if let tweak {
            let tweakData = Array(tweak.utf8)
            let tweakHash = [UInt8](Hash256.hash(data: tweakData))
            guard let tweaked = key.xOnlyTweaked(by: tweakHash) else {
                throw ValidationError("Invalid tweak")
            }
            tweakedKey = tweaked
        } else {
            tweakedKey = key
        }
        let signature = tweakedKey.schnorrSignature(for: message.utf8)
        print("Schnorr signature: \(signature)")
    }
}
