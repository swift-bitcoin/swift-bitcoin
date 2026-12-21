public enum PartiallySignedTxError: Error, Equatable {
    /// External errors / referenced in test vectors
    case invalidPrefix, invalidOrMissingGlobalMap, missingInputMaps, invalidInputMap, missingOutputMaps,
        unlockScriptNonEmpty, witnessNonEmpty, duplicateKey, invalidInputKeyData
    case nonEmptyInputKeyData(String)
    case nonEmptyOutputKeyData(String)
    case transactionIDMismatch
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
