import ArgumentParser
import Bitcoin

struct SchnorrSignMessage: ParsableCommand {
    @Option var secretKey: String
    @Option var tweak: String?
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let secretKeyBytes = try? Base16.decode(secretKey),
            let key = SecretKey(rawRepresentation: secretKeyBytes)
        else {
            throw ValidationError("Invalid secret key")
        }
        let tweakedKey: SecretKey
        if let tweak {
            let tweakData = Array(tweak.utf8)
            let tweakHash = Array(SHA256d.hash(data: tweakData))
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
