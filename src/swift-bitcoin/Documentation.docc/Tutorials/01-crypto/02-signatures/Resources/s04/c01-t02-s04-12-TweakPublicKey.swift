import ArgumentParser
import Bitcoin
import Foundation

struct TweakPublicKey: ParsableCommand {
    @Option var tweak: String
    @Argument var publicKey: String

    func run() throws(ValidationError) {
        guard let pubkey = PublicKey(hex: publicKey) else {
            throw ValidationError("Invalid public key")
        }
        let tweakData = Array(tweak.utf8)
        let tweakHash = [UInt8](Hash256.hash(data: tweakData))
        // TODO: Apply the tweak and output result
    }
}
