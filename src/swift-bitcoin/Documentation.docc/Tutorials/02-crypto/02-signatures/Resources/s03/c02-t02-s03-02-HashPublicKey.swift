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
        let hash = Hash160.hash(data: pubkey.compressedRepresentation)
        print("Hash160 digest: \(Base16.encode(hash))")
    }
}
