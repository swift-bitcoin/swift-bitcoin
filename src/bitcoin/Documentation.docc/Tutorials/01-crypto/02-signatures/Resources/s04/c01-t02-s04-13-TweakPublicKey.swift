import ArgumentParser
import Bitcoin
import Foundation

struct TweakPublicKey: ParsableCommand {
    @Option var tweak: String
    @Argument var publicKey: String

    func run() throws(ValidationError) {
        guard let pubkey = PublicKey(publicKey) else {
            throw ValidationError("Invalid public key")
        }
        let tweakData = Array(tweak.utf8)
        let tweakHash = [UInt8](Hash256.hash(data: tweakData))
        let tweakedPubkey = pubkey.tweakXOnly(tweakHash)
        print("Tweaked public key: \(tweakedPubkey)")
    }
}
