import BitcoinCrypto

/// BIP341 (Taproot)
extension SHA256.Tag {
    static let tapLeaf = Self("TapLeaf")
    static let tapBranch = Self("TapBranch")
    static let tapSighash = Self("TapSighash")
    static let tapTweak = Self("TapTweak")
}
