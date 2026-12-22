extension PartiallySignedTransaction.Output {
    /// The type of an output field: the key type of a record in an output map.
    public enum KeyType: Int, Hashable, Sendable, PSBTKeyType {
        /// Redeem Script. `PSBT_OUT_REDEEM_SCRIPT` in BIP174.
        ///
        /// The redeemScript for this output if it has one.
        ///
        /// Optional for v0 and v2.
        case redeemScript = 0x00

        /// Witness Script. `PSBT_OUT_WITNESS_SCRIPT` in BIP174.
        ///
        /// The witnessScript for this output if it has one.
        ///
        /// Optional for v0 and v2.
        case witnessScript = 0x01

        /// BIP 32 Derivation Path. `PSBT_OUT_BIP32_DERIVATION` in BIP174.
        ///
        /// The master key fingerprint concatenated with the derivation path of the public key. The derivation path is represented as 32-bit little endian unsigned integer indexes concatenated with each other. Public keys are those needed to spend this output. Format: `<4 byte fingerprint> <32-bit little endian uint path element>*`.
        ///
        /// Key data: The public key. Format: `<bytes public key>`.
        ///
        /// Optional for v0 and v2.
        case derivationPath = 0x02

        /// Output amount. `PSBT_OUT_AMOUNT` in BIP370: a 64-bit little endian signed number of satoshis.
        ///
        /// Required for v2. Required exclusion on v0.
        case amount = 0x03

        /// Output script. `PSBT_OUT_SCRIPT` in BIP370: the script public key.
        ///
        /// Required for v2. Required exclusion on v0.
        case script = 0x04

        /// Taproot internal key. `PSBT_OUT_TAP_INTERNAL_KEY` in BIP371.
        case tapInternalKey = 0x05

        /// Taproot script tree, as depth, leaf version and script of each leaf. `PSBT_OUT_TAP_TREE` in BIP371.
        case tapTree = 0x06

        /// Taproot key origin, with the leaves the key is used in. `PSBT_OUT_TAP_BIP32_DERIVATION` in BIP371.
        case tapDerivationPath = 0x07

        /// Proprietary Use Type. `PSBT_OUT_PROPRIETARY` in BIP174.
        ///
        /// Any value data as defined by the proprietary type user.
        ///
        /// Key data: Compact size unsigned integer of the length of the identifier, followed by identifier prefix, followed by a compact size unsigned integer subtype, followed by the key data itself.
        /// Key data format: `<compact size uint identifier length> <bytes identifier> <compact size uint subtype> <bytes subkeydata>`
        ///
        /// Optional for v0 and v2.
        case proprietary = 0xfc
    }
}
