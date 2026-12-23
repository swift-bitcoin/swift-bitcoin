import ArgumentParser
import Bitcoin
import Foundation

struct VerifyRecoverableSignature: ParsableCommand {
    @Option var publicKeyHash: String
    @Argument var signature: String
    @Argument var message: String

    func run() throws(ValidationError) {
        guard let hash = try? Base16Decoder().decode(publicKeyHash) else {
            throw ValidationError("Invalid hexadecimal string")
        }
        guard hash.count == Hash160.Digest.byteCount else {
            throw ValidationError("Hash data must be \(Hash160.Digest.byteCount) bytes long")
        }
        guard let signature = RecoverableSignature(base64Encoded: signature) else {
            throw ValidationError("Invalid signature data")
        }
        let messageData = Array(message.utf8)
        let result =
            if let publicKey = signature.recoverPublicKey(for: messageData) {
                Hash160.hash(data: publicKey.compressedRepresentation).elementsEqual(hash)
            } else {
                false
            }
        print(result ? "Signature is valid" : "Signature is invalid")
    }
}
