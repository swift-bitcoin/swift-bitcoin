public enum PartiallySignedTransactionError: Error, Equatable {
    /// External errors / referenced in test vectors
    case invalidPrefix, invalidOrMissingGlobalMap, missingInputMaps, missingOutputMaps,
        unlockScriptNonEmpty, witnessNonEmpty, duplicateKey
    /// A field whose key data isn't what its type allows: data where there must be none, or a malformed public key,
    /// extended key or proprietary key.
    case invalidKey(PartiallySignedTransaction.Field)
    /// A field whose value isn't in its type's format.
    case invalidValue(PartiallySignedTransaction.Field)
    /// A previous transaction whose ID isn't the one the input spends.
    case transactionIDMismatch
    /// A previous transaction without the output the input spends.
    case previousTransactionMissingOutput
    /// A witness previous output that isn't the previous transaction's output the input spends.
    case witnessPrevoutMismatch
    /// Combiner: the PSBTs are for different transactions, or of different versions.
    case combiningDifferentTransactions
    /// Combiner: both PSBTs have the field, with different values; `nil` for a field of a type this implementation
    /// doesn't know.
    case combiningConflictingValues(PartiallySignedTransaction.Field?)
    /// Signer: the input's `PSBT_IN_SIGHASH_TYPE` is one the signer can't sign with, as `0` (`SIGHASH_DEFAULT`) for
    /// an ECDSA signature.
    case unsupportedSighashType
    /// Signer: the input's sighash type isn't one the signer was told it may sign with.
    case sighashTypeNotAllowed
    /// Extractor: the input has no final script signature or witness yet.
    case unfinalizedInput(Int)
    /// There are bytes after the last output map.
    case extraDataAfterOutputMaps

    // BIP370

    /// A field the PSBT's version excludes: a v2 field in a v0 PSBT, or `PSBT_GLOBAL_UNSIGNED_TX` in a v2 one.
    case excludedField
    /// A v2 PSBT without one of its required fields.
    case missingTransactionVersion, missingInputCount, missingOutputCount, missingPreviousTxID, missingOutputIndex,
        missingOutputAmount, missingOutputScript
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
    /// A `PSBT_GLOBAL_VERSION` this implementation doesn't know.
    case unsupportedVersion
    case missingUnsignedTransaction, missingPreviousOutput, missingWitnessPreviousOutput, missingInputRedeemScript,
        nonSegwitPreviousOutput
    /// A hash preimage that doesn't hash to its key's hash.
    case hashPreimageMismatch

    /// Signer checks
    case wrongRedeemScript, wrongWitnessScript, missingWitnessRedeemScript

    /// Updater: a descriptor with a key that doesn't stand for a single public key, such as a ranged key.
    case descriptorNotDefinite
    /// Updater: a descriptor for another output script.
    case descriptorMismatch
}

extension PartiallySignedTransaction {
    /// The type of a field of a PSBT, and the map it's in.
    public enum Field: Hashable, Sendable {
        case global(KeyType)
        case input(Input.KeyType)
        case output(Output.KeyType)
    }
}
