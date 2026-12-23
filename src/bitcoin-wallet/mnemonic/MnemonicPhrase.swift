import BitcoinCrypto
import Crypto
import Foundation

/// Why a mnemonic phrase couldn't be created.
public enum MnemonicError: Error, Equatable, Sendable {
    /// A word that isn't in the language's word list.
    case unknownWord
    /// A number of words other than 12, 15, 18, 21 or 24.
    case invalidWordCount
    /// The checksum the last word carries doesn't match the others.
    case invalidChecksum
    /// Entropy that isn't 16, 20, 24, 28 or 32 bytes long.
    case invalidEntropyLength
}

/// A BIP39 mnemonic phrase: 12 to 24 words that encode a wallet's entropy, and give its seed.
///
/// Generate a new phrase, or check one the user enters, then use its seed to create the wallet's master key:
///
/// ```swift
/// let phrase = MnemonicPhrase()  // 12 random English words
/// let restored = try MnemonicPhrase("abandon abandon … about")
/// let master = try ExtendedKey(seed: restored.seed(passphrase: "optional passphrase"))
/// ```
///
/// The phrase is as secret as the keys it gives: it deliberately has no `description`, so that it isn't printed or
/// logged by accident. Use ``phrase`` to show it.
public struct MnemonicPhrase: Hashable, Sendable {
    /// A language with a BIP39 word list.
    public enum Language: String, CaseIterable, Hashable, Sendable {
        /// English.
        case english = "en"
        /// Spanish.
        case spanish = "es"
        /// French.
        case french = "fr"
        /// Italian.
        case italian = "it"
        /// Portuguese.
        case portuguese = "pt"
        /// Czech.
        case czech = "cs"
        /// Japanese, whose words are separated by ideographic spaces.
        case japanese = "ja"
        /// Korean.
        case korean = "ko"
        /// Chinese, in simplified characters.
        case chineseSimplified = "zh-Hans"
        /// Chinese, in traditional characters.
        case chineseTraditional = "zh-Hant"

        /// The language's 2048 words, in order.
        var wordList: [String] {
            switch self {
            case .english: mnemonicWordList_en
            case .spanish: mnemonicWordList_es
            case .french: mnemonicWordList_fr
            case .italian: mnemonicWordList_it
            case .portuguese: mnemonicWordList_pt
            case .czech: mnemonicWordList_cs
            case .japanese: mnemonicWordList_jp
            case .korean: mnemonicWordList_ko
            case .chineseSimplified: mnemonicWordList_zh
            case .chineseTraditional: mnemonicWordList_zhHant
            }
        }

        /// What separates the words of a phrase: an ideographic space in Japanese, a space otherwise.
        var separator: String { self == .japanese ? "\u{3000}" : " " }
    }

    /// The words, in order.
    public let words: [String]

    /// The language of the words.
    public let language: Language

    /// The words separated by spaces (ideographic spaces in Japanese), as they're shown and written down.
    public var phrase: String { words.joined(separator: language.separator) }

    /// Checks a phrase, such as one a user enters to restore a wallet.
    ///
    /// - Parameters:
    ///   - phrase: The words, separated by any whitespace.
    ///   - language: The language of the words.
    /// - Throws: ``MnemonicError``, when a word isn't in the word list, the number of words is wrong, or the
    ///   checksum doesn't match.
    public init(_ phrase: String, language: Language = .english) throws(MnemonicError) {
        let words = phrase.split(whereSeparator: \.isWhitespace).map(String.init)
        guard [12, 15, 18, 21, 24].contains(words.count) else { throw .invalidWordCount }
        let wordList = language.wordList
        var bits = [Bool]()
        for word in words {
            guard let index = wordList.firstIndex(of: word) else { throw .unknownWord }
            bits += (0..<Self.bitsPerWord).map { index >> (Self.bitsPerWord - 1 - $0) & 1 == 1 }
        }
        let checksumBitCount = words.count / 3
        let entropy = Self.bytes(bits.dropLast(checksumBitCount))
        guard Self.checksum(entropy, checksumBitCount) == Array(bits.suffix(checksumBitCount)) else {
            throw .invalidChecksum
        }
        self.words = words
        self.language = language
    }

    /// Creates the phrase that encodes `entropy`.
    ///
    /// - Parameters:
    ///   - entropy: 16, 20, 24, 28 or 32 bytes of entropy, for 12, 15, 18, 21 or 24 words.
    ///   - language: The language of the words.
    /// - Throws: ``MnemonicError/invalidEntropyLength`` for entropy of another length.
    public init(entropy: [UInt8], language: Language = .english) throws(MnemonicError) {
        guard [16, 20, 24, 28, 32].contains(entropy.count) else { throw .invalidEntropyLength }
        self.init(validEntropy: entropy, language: language)
    }

    /// The phrase of entropy of a valid length.
    private init(validEntropy entropy: [UInt8], language: Language) {
        let checksumBitCount = entropy.count / 4
        let bits =
            entropy.flatMap { byte in (0..<8).map { byte >> (7 - $0) & 1 == 1 } }
            + Self.checksum(entropy, checksumBitCount)
        let wordList = language.wordList
        words = stride(from: 0, to: bits.count, by: Self.bitsPerWord).map { start in
            wordList[bits[start..<start + Self.bitsPerWord].reduce(0) { $0 << 1 | ($1 ? 1 : 0) }]
        }
        self.language = language
    }

    /// Generates a phrase from new, cryptographically secure random entropy.
    ///
    /// - Parameters:
    ///   - wordCount: The number of words: 12, 15, 18, 21 or 24, for 128 to 256 bits of entropy.
    ///   - language: The language of the words.
    /// - Precondition: `wordCount` is 12, 15, 18, 21 or 24.
    public init(wordCount: Int = 12, language: Language = .english) {
        precondition([12, 15, 18, 21, 24].contains(wordCount), "A mnemonic phrase has 12, 15, 18, 21 or 24 words")
        var generator = SystemRandomNumberGenerator()
        let entropy = (0..<wordCount * 4 / 3).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        self.init(validEntropy: entropy, language: language)
    }

    /// The 64-byte BIP39 seed, from which ``ExtendedKey/init(seed:mainnet:)-([UInt8],_)`` creates the master key.
    ///
    /// - Parameter passphrase: An optional passphrase, which gives a different seed, and so a different wallet, for
    ///   each value.
    public func seed(passphrase: String = "") -> [UInt8] {
        let password = Array(phrase.decomposedStringWithCompatibilityMapping.utf8)
        let salt = Array(("mnemonic" + passphrase).decomposedStringWithCompatibilityMapping.utf8)
        // PBKDF2-HMAC-SHA512 with 2048 rounds; the 64-byte output is a single block.
        let key = SymmetricKey(data: password)
        var block = Array(HMAC<SHA512>.authenticationCode(for: salt + [0, 0, 0, 1], using: key))
        var seed = block
        for _ in 1..<2048 {
            block = Array(HMAC<SHA512>.authenticationCode(for: block, using: key))
            for i in seed.indices { seed[i] ^= block[i] }
        }
        return seed
    }

    private static let bitsPerWord = 11

    /// The first `count` bits of the SHA-256 of `entropy`.
    private static func checksum(_ entropy: [UInt8], _ count: Int) -> [Bool] {
        let hash = Array(Crypto::SHA256.hash(data: entropy))
        return (0..<count).map { hash[$0 / 8] >> (7 - $0 % 8) & 1 == 1 }
    }

    /// Packs bits into bytes, most significant first.
    private static func bytes(_ bits: ArraySlice<Bool>) -> [UInt8] {
        stride(from: bits.startIndex, to: bits.endIndex, by: 8).map { start in
            bits[start..<start + 8].reduce(0) { $0 << 1 | ($1 ? 1 : 0) }
        }
    }
}
