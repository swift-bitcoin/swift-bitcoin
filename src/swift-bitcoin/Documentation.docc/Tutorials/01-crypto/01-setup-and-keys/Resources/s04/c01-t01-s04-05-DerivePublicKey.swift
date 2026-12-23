import ArgumentParser
import Bitcoin

struct DerivePublicKey: ParsableCommand {
    @Argument var secretKey: String

    func run() throws(ValidationError) {
        guard let key = SecretKey(hex: secretKey) else {
            throw ValidationError("Invalid secret key")
        }
        let pubkey = key.publicKey
        print("Public key: \(pubkey)")
    }
}
