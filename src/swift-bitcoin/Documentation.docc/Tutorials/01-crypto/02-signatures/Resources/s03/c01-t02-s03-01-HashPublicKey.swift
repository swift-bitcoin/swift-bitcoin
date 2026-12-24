import ArgumentParser
import Bitcoin

struct HashPublicKey: ParsableCommand {
    @Argument var publicKey: String

    func run() throws(ValidationError) {
        guard let publicKeyBytes = try? Base16.decode(publicKey),
            let pubkey = PublicKey(compressedRepresentation: publicKeyBytes)
        else {
            throw ValidationError("Invalid public key")
        }
        // TODO: Hash the public key using the Hash-160 algorithm
    }
}
