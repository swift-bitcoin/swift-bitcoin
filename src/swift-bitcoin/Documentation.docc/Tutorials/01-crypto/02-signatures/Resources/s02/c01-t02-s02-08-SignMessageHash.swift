import ArgumentParser
import Bitcoin

struct SignMessageHash: ParsableCommand {
    @Option var secretKey: String
    @Argument var hash: String

    func run() throws(ValidationError) {
        guard let secretKeyBytes = try? Base16.decode(secretKey),
            let key = SecretKey(rawRepresentation: secretKeyBytes)
        else {
            throw ValidationError("Invalid secret key")
        }
        guard let hash = try? Base16.decode(hash) else {
            throw ValidationError("Invalid hexadecimal string")
        }
        guard hash.count == SHA256d.Digest.byteCount else {
            throw ValidationError("Hash data must be \(SHA256d.Digest.byteCount) bytes long")
        }
        let signature = key.ecdsaSignature(forHash: hash)
        print("ECDSA signature: \(signature)")
    }
}
