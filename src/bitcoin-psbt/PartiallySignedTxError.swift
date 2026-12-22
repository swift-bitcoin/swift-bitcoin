public enum PartiallySignedTxError: Error, Equatable {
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
    case unsupportedVersion, missingVersion, invalidVersionEncoding, invalidVersion, invalidUnsignedVersionKey,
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
