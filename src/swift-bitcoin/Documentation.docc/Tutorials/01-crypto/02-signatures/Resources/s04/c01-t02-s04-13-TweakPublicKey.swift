import ArgumentParser
import Bitcoin

struct TweakPublicKey: ParsableCommand {
    @Option var tweak: String
    @Argument var publicKey: String

    func run() throws(ValidationError) {
        guard let publicKeyBytes = try? Base16.decode(publicKey),
            let pubkey = PublicKey(compressedRepresentation: publicKeyBytes)
        else {
            throw ValidationError("Invalid public key")
        }
        let tweakData = Array(tweak.utf8)
        let tweakHash = Array(SHA256d.hash(data: tweakData))
        guard let tweakedPubkey = pubkey.xOnlyTweaked(by: tweakHash) else {
            throw ValidationError("Invalid tweak")
        }
        print("Tweaked public key: \(tweakedPubkey)")
    }
}
