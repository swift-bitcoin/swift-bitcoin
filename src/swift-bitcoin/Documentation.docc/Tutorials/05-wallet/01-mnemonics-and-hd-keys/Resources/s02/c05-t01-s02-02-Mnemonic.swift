import ArgumentParser
import BitcoinCrypto
import BitcoinWallet
import Foundation

struct Mnemonic: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Create a mnemonic phrase from entropy and derive its seed.")

    @Option(help: "Entropy in hexadecimal (16, 20, 24, 28 or 32 bytes).")
    var entropyHex: String = "00000000000000000000000000000000"

    @Option(help: "The BIP39 passphrase (empty by default).")
    var passphrase: String = "TREZOR"

    func run() throws {
        let entropy: [UInt8]
        do {
            entropy = try Base16.decode(entropyHex)
        } catch {
            throw ValidationError("The entropy is not valid hexadecimal.")
        }
        let mnemonic: MnemonicPhrase
        do {
            mnemonic = try MnemonicPhrase(entropy: entropy)
        } catch {
            throw ValidationError("Invalid entropy: \(error)")
        }
        print("Entropy:", Base16.encode(entropy))
        print("Phrase:", mnemonic.phrase)
        print("Words:", mnemonic.words.count)

        let seed = mnemonic.seed(passphrase: passphrase)
        print("Seed (passphrase \"\(passphrase)\"):", Base16.encode(seed))
        print("Seed bytes:", seed.count)

        let parsed = try MnemonicPhrase(mnemonic.phrase)
        print("Round-trip valid:", parsed == mnemonic)
    }
}
