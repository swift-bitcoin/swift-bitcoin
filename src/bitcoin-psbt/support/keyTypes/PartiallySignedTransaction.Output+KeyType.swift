extension PartiallySignedTransaction.Output {
    /// The type of a field of an output map.
    ///
    /// Each case's raw value is the key type BIP174 and the BIPs that extend it assign. Errors about an output field
    /// identify it as ``PartiallySignedTransaction/Field/output(_:)`` with one of these.
    public enum KeyType: Int, Hashable, Sendable, PSBTKeyType {
        /// The redeem script of a pay-to-script-hash output, `PSBT_OUT_REDEEM_SCRIPT` (BIP174).
        ///
        /// See ``PartiallySignedTransaction/Output/redeemScript``.
        case redeemScript = 0x00

        /// The witness script of a pay-to-witness-script-hash output, `PSBT_OUT_WITNESS_SCRIPT` (BIP174).
        ///
        /// See ``PartiallySignedTransaction/Output/witnessScript``.
        case witnessScript = 0x01

        /// The BIP32 origin of a public key, `PSBT_OUT_BIP32_DERIVATION` (BIP174).
        ///
        /// The key data is the public key. See ``PartiallySignedTransaction/Output/derivationPaths``.
        case derivationPath = 0x02

        /// The output's amount, `PSBT_OUT_AMOUNT` (BIP370).
        ///
        /// Required in version 2 PSBTs, and not allowed in version 0 PSBTs. See
        /// ``PartiallySignedTransaction/Output/value``.
        case amount = 0x03

        /// The output's script, `PSBT_OUT_SCRIPT` (BIP370).
        ///
        /// Required in version 2 PSBTs, and not allowed in version 0 PSBTs. See
        /// ``PartiallySignedTransaction/Output/script``.
        case script = 0x04

        /// The taproot internal key, `PSBT_OUT_TAP_INTERNAL_KEY` (BIP371).
        ///
        /// See ``PartiallySignedTransaction/Output/tapInternalKey``.
        case tapInternalKey = 0x05

        /// The leaves of the taproot script tree, `PSBT_OUT_TAP_TREE` (BIP371).
        ///
        /// See ``PartiallySignedTransaction/Output/tapTree``.
        case tapTree = 0x06

        /// The BIP32 origin of an x-only public key, with the leaves it's used in, `PSBT_OUT_TAP_BIP32_DERIVATION`
        /// (BIP371).
        ///
        /// The key data is the x-only public key. See ``PartiallySignedTransaction/Output/tapDerivationPaths``.
        case tapDerivationPath = 0x07

        /// A field for proprietary use, `PSBT_OUT_PROPRIETARY` (BIP174).
        ///
        /// The key data is an identifier, a subtype and the subtype's key data. See
        /// ``PartiallySignedTransaction/Output/proprietaryFields``.
        case proprietary = 0xfc
    }
}

extension PartiallySignedTransaction.Output.KeyType: CustomStringConvertible {
    /// The key type's name in its BIP, as `PSBT_OUT_REDEEM_SCRIPT`.
    public var description: String {
        switch self {
        case .redeemScript: "PSBT_OUT_REDEEM_SCRIPT"
        case .witnessScript: "PSBT_OUT_WITNESS_SCRIPT"
        case .derivationPath: "PSBT_OUT_BIP32_DERIVATION"
        case .amount: "PSBT_OUT_AMOUNT"
        case .script: "PSBT_OUT_SCRIPT"
        case .tapInternalKey: "PSBT_OUT_TAP_INTERNAL_KEY"
        case .tapTree: "PSBT_OUT_TAP_TREE"
        case .tapDerivationPath: "PSBT_OUT_TAP_BIP32_DERIVATION"
        case .proprietary: "PSBT_OUT_PROPRIETARY"
        }
    }
}
