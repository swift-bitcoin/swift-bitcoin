import ArgumentParser
import BitcoinCrypto
import BitcoinWallet
import Foundation

/// Create a mnemonic seed (BIP39) from entropy.
///
/// WARNING: mnemonic should be created from properly generated entropy.
///
struct MnemonicNew: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Create a mnemonic seed (BIP39) from entropy.",
        discussion: "WARNING: mnemonic should be created from properly generated entropy."
    )

    @Option(name: .shortAndLong, help: "Language code of the word list to use.")
    var language = "en"

    @Argument(help: "Entropy in hexadecimal binary representation.")
    var entropy: String

    mutating func run() throws {
        let entropyHex = entropy
        guard let entropy = [UInt8](hex: entropyHex) else {
            throw ValidationError("Invalid hexadecimal value: entropy")
        }
        let mnemonicPhrase: MnemonicPhrase
        do {
            mnemonicPhrase = try MnemonicPhrase(entropy: entropy, language: mnemonicLanguage(language))
        } catch {
            throw ValidationError("Invalid value: entropy / language")
        }
        let result = mnemonicPhrase.phrase
        print(result)
    }
}

/// The word list language of a code: `en`, `es`, `fr`, `it`, `pt`, `cs`, `ja`, `ko`, `zh-Hans` or `zh-Hant` (also
/// `jp` and `zh`).
func mnemonicLanguage(_ code: String) throws -> MnemonicPhrase.Language {
    let aliases = ["jp": "ja", "zh": "zh-Hans"]
    guard let language = MnemonicPhrase.Language(rawValue: aliases[code] ?? code) else {
        throw ValidationError("Invalid language value: language")
    }
    return language
}
