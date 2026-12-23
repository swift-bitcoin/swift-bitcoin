import Foundation

public import enum BitcoinCrypto.Base58 // Internal
public import struct BitcoinCrypto.SecretKey

/// Wallet Import Format (WIF) encoding of secret keys.
extension SecretKey {
    /// A secret key in Wallet Import Format (WIF): Base58Check text such as `L1aW4aubDFB7yfras2S1mN3bqg9nwySY8nkoLmJebSLD5BWv3ENZ`,
    /// which also says the network and whether the key's public key is compressed.
    ///
    /// Its text form is the secret key itself: keep it as secret as the key.
    ///
    /// ```swift
    /// let wif = try #require(SecretKey.WIF("L1aW4aubDFB7yfras2S1mN3bqg9nwySY8nkoLmJebSLD5BWv3ENZ"))
    /// wif.isCompressed  // true
    /// let text = SecretKey.WIF(secretKey, mainnet: false).serialized  // c…
    /// ```
    public struct WIF: Hashable, Sendable {
        /// The secret key.
        public let secretKey: SecretKey

        /// Whether the key is for mainnet; otherwise it's for testnet, signet or regtest, which share their version
        /// byte.
        public let isMainnet: Bool

        /// Whether addresses and scripts use the key's compressed public key, as every modern wallet does.
        public let isCompressed: Bool

        /// Creates the WIF of a secret key.
        public init(_ secretKey: SecretKey, isCompressed: Bool = true, mainnet: Bool = true) {
            self.secretKey = secretKey
            self.isCompressed = isCompressed
            isMainnet = mainnet
        }

        /// Decodes a WIF, or returns `nil` if the text isn't one.
        public init?(_ serialized: String) {
            guard var data = try? Base58.decode(serialized), let version = data.first,
                version == Self.versionMain || version == Self.versionTest
            else { return nil }
            data.removeFirst()
            if data.count == SecretKey.byteCount + 1 {
                guard data.removeLast() == 0x01 else { return nil }
                isCompressed = true
            } else {
                guard data.count == SecretKey.byteCount else { return nil }
                isCompressed = false
            }
            guard let secretKey = SecretKey(data) else { return nil }
            self.secretKey = secretKey
            isMainnet = version == Self.versionMain
        }

        /// The WIF text: starting with `K` or `L` (`5` uncompressed) for mainnet, `c` (`9` uncompressed) otherwise.
        public var serialized: String {
            Base58.encode(
                [isMainnet ? Self.versionMain : Self.versionTest] + secretKey.data + (isCompressed ? [0x01] : []))
        }

        private static let versionMain = UInt8(0x80)
        private static let versionTest = UInt8(0xef)
    }

    /// Decodes a secret key in Wallet Import Format, or returns `nil` if the text isn't one; ``WIF`` also gives the
    /// network and whether the public key is compressed.
    public init?(wif: String) {
        guard let wif = WIF(wif) else { return nil }
        self = wif.secretKey
    }
}
