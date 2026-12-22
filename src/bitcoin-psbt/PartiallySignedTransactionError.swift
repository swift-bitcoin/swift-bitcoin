public enum PartiallySignedTransactionError: Error, Equatable {
    /// External errors / referenced in test vectors
    case invalidPrefix, invalidOrMissingGlobalMap, missingInputMaps, invalidInputMap, missingOutputMaps,
        unlockScriptNonEmpty, witnessNonEmpty, duplicateKey, invalidInputKeyData
    case nonEmptyInputKeyData(String)
    case nonEmptyOutputKeyData(String)
    case transactionIDMismatch
    /// Creator: there isn't one input map for each input of the transaction.
    case inputMapCountMismatch
    /// Creator: there isn't one output map for each output of the transaction.
    case outputMapCountMismatch
    /// Combiner: the PSBTs are for different transactions, or of different versions.
    case combiningDifferentTransactions
    /// Signer: the input's `PSBT_IN_SIGHASH_TYPE` is one the signer can't sign with, as `0` (`SIGHASH_DEFAULT`) for
    /// an ECDSA signature.
    case unsupportedSighashType
    /// Extractor: the input has no final script signature or witness yet.
    case unfinalizedInput(Int)
    /// There are bytes after the last output map.
    case extraDataAfterOutputMaps
    /// Creator: an input map's outpoint, sequence or required lock time isn't the transaction's input's.
    case inputMapMismatch
    /// Creator: an output map's amount or script isn't the transaction's output's.
    case outputMapMismatch

    // BIP370

    /// A field the PSBT's version excludes: a v2 field in a v0 PSBT, or `PSBT_GLOBAL_UNSIGNED_TX` in a v2 one.
    case excludedField
    /// A v2 PSBT without one of its required fields.
    case missingTransactionVersion, missingInputCount, missingOutputCount, missingPreviousTxID, missingOutputIndex,
        missingOutputAmount, missingOutputScript
    /// A v2 field whose key data isn't empty, or whose value isn't in the field's format.
    case invalidGlobalField(String)
    case invalidInputField(String)
    case invalidOutputField(String)
    /// A required time-based lock time under 500000000, or a required height-based one of 0 or 500000000 or more.
    case invalidRequiredLocktime
    /// The inputs require lock times of different kinds, so the transaction's lock time can't be determined.
    case indeterminateLocktime
    /// Something only v2 PSBTs have or allow, as constructing or setting an input's sequence.
    case requiresVersion2
    /// Constructor: `PSBT_GLOBAL_TX_MODIFIABLE` doesn't let inputs be added or removed.
    case inputsNotModifiable
    /// Constructor: `PSBT_GLOBAL_TX_MODIFIABLE` doesn't let outputs be added or removed.
    case outputsNotModifiable
    /// Constructor: the change would change the lock time that inputs are already signed with.
    case locktimeChangesSignedInputs
    /// Constructor: the change would move a `SIGHASH_SINGLE` signature's input or the output it signs.
    case sighashSinglePairChanged
    /// Creator: the transaction's version is under 2 while inputs or outputs may be added (BIP370).
    case transactionVersionTooLow
    /// Conversion to v0 of a v2 PSBT whose inputs require lock times.
    case requiredLocktimesInV0
    case unsupportedVersion, invalidVersionEncoding, invalidUnsignedVersionKey,
        missingUnsignedTransaction, invalidUnsignedTransaction, invalidUnsignedTransactionKey, invalidProprietaryKey,
        invalidInputPreviousTransaction, invalidInputPreviousOutput, invalidInputSighashType, invalidInputRedeemScript,
        invalidInputWitnessScript, missingPreviousOutput, missingWitnessPreviousOutput, missingInputRedeemScript,
        invalidInputFinalScriptSig, invalidInputFinalScriptWitness, nonSegwitPreviousOutput, invalidOutputRedeemScript,
        invalidOutputWitnessScript, invalidExtendedPublicKey, invalidPublicKeyDerivation, invalidPublicKey,
        invalidSignature, hashPreimageMismatch

    /// Signer checks
    case wrongRedeemScript, wrongWitnessScript, missingWitnessRedeemScript

    /// Updater: a descriptor with a key that doesn't stand for a single public key, such as a ranged key.
    case descriptorNotDefinite
    /// Updater: a descriptor for another output script.
    case descriptorMismatch
}
