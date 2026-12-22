protocol PSBTKeyType: CaseIterable, RawRepresentable where RawValue == Int {}

extension PartiallySignedTransaction {
    /// The type of a field of a PSBT's global map.
    ///
    /// Each case's raw value is the key type BIP174 and the BIPs that extend it assign. Errors about a global field
    /// identify it as ``Field/global(_:)`` with one of these.
    public enum KeyType: Int, Hashable, Sendable, PSBTKeyType {
        /// The unsigned transaction, `PSBT_GLOBAL_UNSIGNED_TX` (BIP174).
        ///
        /// The value is the transaction in its serialization without witnesses, with empty script signatures.
        /// Required in version 0 PSBTs, and not allowed in version 2 PSBTs. See
        /// ``PartiallySignedTransaction/unsignedTransaction``.
        case unsignedTransaction = 0x00

        /// The BIP32 origin of an extended public key, `PSBT_GLOBAL_XPUB` (BIP174).
        ///
        /// The key data is the 78-byte extended public key, and the value its master key fingerprint and derivation
        /// path. See ``PartiallySignedTransaction/extendedPublicKeys``.
        case extendedPublicKey = 0x01

        /// The transaction's version, `PSBT_GLOBAL_TX_VERSION` (BIP370).
        ///
        /// Required in version 2 PSBTs, and not allowed in version 0 PSBTs. See
        /// ``PartiallySignedTransaction/transactionVersion``.
        case transactionVersion = 0x02

        /// The lock time to use when no input requires one, `PSBT_GLOBAL_FALLBACK_LOCKTIME` (BIP370).
        ///
        /// Optional in version 2 PSBTs, and not allowed in version 0 PSBTs. See
        /// ``PartiallySignedTransaction/fallbackLocktime``.
        case fallbackLocktime = 0x03

        /// The number of inputs, `PSBT_GLOBAL_INPUT_COUNT` (BIP370).
        ///
        /// Required in version 2 PSBTs, and not allowed in version 0 PSBTs.
        case inputCount = 0x04

        /// The number of outputs, `PSBT_GLOBAL_OUTPUT_COUNT` (BIP370).
        ///
        /// Required in version 2 PSBTs, and not allowed in version 0 PSBTs.
        case outputCount = 0x05

        /// What constructors may change, `PSBT_GLOBAL_TX_MODIFIABLE` (BIP370).
        ///
        /// Optional in version 2 PSBTs, and not allowed in version 0 PSBTs. See
        /// ``PartiallySignedTransaction/modifiable``.
        case modifiable = 0x06

        /// The PSBT's version, `PSBT_GLOBAL_VERSION` (BIP174).
        ///
        /// Optional in version 0 PSBTs, which it's 0 for, and required in version 2 PSBTs. See
        /// ``PartiallySignedTransaction/version``.
        case version = 0xfb

        /// A field for proprietary use, `PSBT_GLOBAL_PROPRIETARY` (BIP174).
        ///
        /// The key data is an identifier, a subtype and the subtype's key data. See
        /// ``PartiallySignedTransaction/proprietaryFields``.
        case proprietary = 0xfc
    }
}

extension PartiallySignedTransaction.KeyType: CustomStringConvertible {
    /// The key type's name in its BIP, as `PSBT_GLOBAL_UNSIGNED_TX`.
    public var description: String {
        switch self {
        case .unsignedTransaction: "PSBT_GLOBAL_UNSIGNED_TX"
        case .extendedPublicKey: "PSBT_GLOBAL_XPUB"
        case .transactionVersion: "PSBT_GLOBAL_TX_VERSION"
        case .fallbackLocktime: "PSBT_GLOBAL_FALLBACK_LOCKTIME"
        case .inputCount: "PSBT_GLOBAL_INPUT_COUNT"
        case .outputCount: "PSBT_GLOBAL_OUTPUT_COUNT"
        case .modifiable: "PSBT_GLOBAL_TX_MODIFIABLE"
        case .version: "PSBT_GLOBAL_VERSION"
        case .proprietary: "PSBT_GLOBAL_PROPRIETARY"
        }
    }
}
