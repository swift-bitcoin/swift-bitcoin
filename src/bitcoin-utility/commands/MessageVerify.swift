import ArgumentParser
import BitcoinCrypto
import BitcoinWallet
import Crypto

/// Verifies a message signatue using the specified Bitcoin address.
struct MessageVerify: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Verifies a message signatue using the specified Bitcoin address."
    )

    @Argument(help: "The Bitcoin address used to verify the signature.")
    var address: String

    @Argument(help: "The signature encoded in Base64 format.")
    var sig: String

    @Argument(help: "The message to verify.")
    var message: String

    mutating func run() throws {
        // Decode P2PKH address
        guard let address = LegacyAddress(address) else {
            throw ValidationError("Invalid P2PKH address: address")
        }
        let messageData = Array(message.utf8)
        guard let sigData = Base64.decode(sig) else {
            throw ValidationError("Invalid Base64-encoded signature: signature")
        }
        guard let sig = RecoverableSignature(sigData) else {
            throw ValidationError("Invalid signature data: signature")
        }
        let result =
            if let pubkey = sig.recoverPubkey(messageData: messageData) {
                [UInt8](Hash160.hash(data: pubkey.data)).elementsEqual(address.hash)
            } else {
                false
            }
        print(result)
    }
}
