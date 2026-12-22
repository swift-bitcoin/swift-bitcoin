extension PartiallySignedTransaction.Input {
    /// The type of a field of an input map.
    ///
    /// Each case's raw value is the key type BIP174 and the BIPs that extend it assign. Errors about an input field
    /// identify it as ``PartiallySignedTransaction/Field/input(_:)`` with one of these.
    public enum KeyType: Int, Hashable, Sendable, PSBTKeyType {
        /// The transaction the input spends an output of, `PSBT_IN_NON_WITNESS_UTXO` (BIP174).
        ///
        /// See ``PartiallySignedTransaction/Input/previousTransaction``.
        case previousTransaction = 0x00

        /// The segwit output the input spends, `PSBT_IN_WITNESS_UTXO` (BIP174).
        ///
        /// See ``PartiallySignedTransaction/Input/witnessPreviousOutput``.
        case witnessPreviousOutput = 0x01

        /// An ECDSA signature, `PSBT_IN_PARTIAL_SIG` (BIP174).
        ///
        /// The key data is the public key the signature is for. See
        /// ``PartiallySignedTransaction/Input/partialSignatures``.
        case partialSignature = 0x02

        /// The sighash type signatures must have, `PSBT_IN_SIGHASH_TYPE` (BIP174).
        ///
        /// See ``PartiallySignedTransaction/Input/sighashType``.
        case sighashType = 0x03

        /// The redeem script of a pay-to-script-hash output, `PSBT_IN_REDEEM_SCRIPT` (BIP174).
        ///
        /// See ``PartiallySignedTransaction/Input/redeemScript``.
        case redeemScript = 0x04

        /// The witness script of a pay-to-witness-script-hash output, `PSBT_IN_WITNESS_SCRIPT` (BIP174).
        ///
        /// See ``PartiallySignedTransaction/Input/witnessScript``.
        case witnessScript = 0x05

        /// The BIP32 origin of a public key, `PSBT_IN_BIP32_DERIVATION` (BIP174).
        ///
        /// The key data is the public key. See ``PartiallySignedTransaction/Input/derivationPaths``.
        case derivationPath = 0x06

        /// The finalized script signature, `PSBT_IN_FINAL_SCRIPTSIG` (BIP174).
        ///
        /// See ``PartiallySignedTransaction/Input/finalScriptSig``.
        case finalScriptSig = 0x07

        /// The finalized witness, `PSBT_IN_FINAL_SCRIPTWITNESS` (BIP174).
        ///
        /// See ``PartiallySignedTransaction/Input/finalScriptWitness``.
        case finalScriptWitness = 0x08

        /// A RIPEMD160 preimage, `PSBT_IN_RIPEMD160` (BIP174).
        ///
        /// The key data is the 20-byte hash. See ``PartiallySignedTransaction/Input/ripemd160Preimages``.
        case ripemd160Preimage = 0x0a

        /// A SHA256 preimage, `PSBT_IN_SHA256` (BIP174).
        ///
        /// The key data is the 32-byte hash. See ``PartiallySignedTransaction/Input/sha256Preimages``.
        case sha256Preimage = 0x0b

        /// A HASH160 preimage, `PSBT_IN_HASH160` (BIP174): SHA256 followed by RIPEMD160.
        ///
        /// The key data is the 20-byte hash. See ``PartiallySignedTransaction/Input/hash160Preimages``.
        case hash160Preimage = 0x0c

        /// A HASH256 preimage, `PSBT_IN_HASH256` (BIP174): SHA256 twice.
        ///
        /// The key data is the 32-byte hash. See ``PartiallySignedTransaction/Input/hash256Preimages``.
        case hash256Preimage = 0x0d

        /// The ID of the transaction the input spends from, `PSBT_IN_PREVIOUS_TXID` (BIP370).
        ///
        /// Required in version 2 PSBTs, and not allowed in version 0 PSBTs. See
        /// ``PartiallySignedTransaction/Input/outpoint``.
        case previousTransactionID = 0x0e

        /// The index of the output the input spends, `PSBT_IN_OUTPUT_INDEX` (BIP370).
        ///
        /// Required in version 2 PSBTs, and not allowed in version 0 PSBTs. See
        /// ``PartiallySignedTransaction/Input/outpoint``.
        case outputIndex = 0x0f

        /// The input's sequence number, `PSBT_IN_SEQUENCE` (BIP370).
        ///
        /// Optional in version 2 PSBTs, and not allowed in version 0 PSBTs. See
        /// ``PartiallySignedTransaction/Input/sequence``.
        case sequence = 0x10

        /// The earliest time the input may be spent at, `PSBT_IN_REQUIRED_TIME_LOCKTIME` (BIP370).
        ///
        /// Optional in version 2 PSBTs, and not allowed in version 0 PSBTs. See
        /// ``PartiallySignedTransaction/Input/requiredTimeLocktime``.
        case requiredTimeLocktime = 0x11

        /// The earliest block height the input may be spent at, `PSBT_IN_REQUIRED_HEIGHT_LOCKTIME` (BIP370).
        ///
        /// Optional in version 2 PSBTs, and not allowed in version 0 PSBTs. See
        /// ``PartiallySignedTransaction/Input/requiredHeightLocktime``.
        case requiredHeightLocktime = 0x12

        /// A taproot key-path signature, `PSBT_IN_TAP_KEY_SIG` (BIP371).
        ///
        /// See ``PartiallySignedTransaction/Input/tapKeySignature``.
        case tapKeySignature = 0x13

        /// A taproot script-path signature, `PSBT_IN_TAP_SCRIPT_SIG` (BIP371).
        ///
        /// The key data is the x-only public key and the hash of the leaf it signs for. See
        /// ``PartiallySignedTransaction/Input/tapScriptSignatures``.
        case tapScriptSignature = 0x14

        /// A taproot leaf script and its leaf version, `PSBT_IN_TAP_LEAF_SCRIPT` (BIP371).
        ///
        /// The key data is the leaf's control block. See ``PartiallySignedTransaction/Input/tapLeafScripts``.
        case tapLeafScript = 0x15

        /// The BIP32 origin of an x-only public key, with the leaves it's used in, `PSBT_IN_TAP_BIP32_DERIVATION`
        /// (BIP371).
        ///
        /// The key data is the x-only public key. See ``PartiallySignedTransaction/Input/tapDerivationPaths``.
        case tapDerivationPath = 0x16

        /// The taproot internal key, `PSBT_IN_TAP_INTERNAL_KEY` (BIP371).
        ///
        /// See ``PartiallySignedTransaction/Input/tapInternalKey``.
        case tapInternalKey = 0x17

        /// The merkle root of the taproot script tree, `PSBT_IN_TAP_MERKLE_ROOT` (BIP371).
        ///
        /// See ``PartiallySignedTransaction/Input/tapMerkleRoot``.
        case tapMerkleRoot = 0x18

        /// A field for proprietary use, `PSBT_IN_PROPRIETARY` (BIP174).
        ///
        /// The key data is an identifier, a subtype and the subtype's key data. See
        /// ``PartiallySignedTransaction/Input/proprietaryFields``.
        case proprietary = 0xfc
    }
}

extension PartiallySignedTransaction.Input.KeyType: CustomStringConvertible {
    /// The key type's name in its BIP, as `PSBT_IN_NON_WITNESS_UTXO`.
    public var description: String {
        switch self {
        case .previousTransaction: "PSBT_IN_NON_WITNESS_UTXO"
        case .witnessPreviousOutput: "PSBT_IN_WITNESS_UTXO"
        case .partialSignature: "PSBT_IN_PARTIAL_SIG"
        case .sighashType: "PSBT_IN_SIGHASH_TYPE"
        case .redeemScript: "PSBT_IN_REDEEM_SCRIPT"
        case .witnessScript: "PSBT_IN_WITNESS_SCRIPT"
        case .derivationPath: "PSBT_IN_BIP32_DERIVATION"
        case .finalScriptSig: "PSBT_IN_FINAL_SCRIPTSIG"
        case .finalScriptWitness: "PSBT_IN_FINAL_SCRIPTWITNESS"
        case .ripemd160Preimage: "PSBT_IN_RIPEMD160"
        case .sha256Preimage: "PSBT_IN_SHA256"
        case .hash160Preimage: "PSBT_IN_HASH160"
        case .hash256Preimage: "PSBT_IN_HASH256"
        case .previousTransactionID: "PSBT_IN_PREVIOUS_TXID"
        case .outputIndex: "PSBT_IN_OUTPUT_INDEX"
        case .sequence: "PSBT_IN_SEQUENCE"
        case .requiredTimeLocktime: "PSBT_IN_REQUIRED_TIME_LOCKTIME"
        case .requiredHeightLocktime: "PSBT_IN_REQUIRED_HEIGHT_LOCKTIME"
        case .tapKeySignature: "PSBT_IN_TAP_KEY_SIG"
        case .tapScriptSignature: "PSBT_IN_TAP_SCRIPT_SIG"
        case .tapLeafScript: "PSBT_IN_TAP_LEAF_SCRIPT"
        case .tapDerivationPath: "PSBT_IN_TAP_BIP32_DERIVATION"
        case .tapInternalKey: "PSBT_IN_TAP_INTERNAL_KEY"
        case .tapMerkleRoot: "PSBT_IN_TAP_MERKLE_ROOT"
        case .proprietary: "PSBT_IN_PROPRIETARY"
        }
    }
}
