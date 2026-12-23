import ArgumentParser
import Bitcoin

struct HashPublicKey: ParsableCommand {
    @Argument var publicKey: String

    func run() throws(ValidationError) {
        guard let pubkey = PublicKey(hex: publicKey) else {
            throw ValidationError("Invalid public key")
        }
        let hash = Hash160.hash(data: pubkey.compressedRepresentation)
        print("Hash-160 Digest: \(hash)")
    }
}
