/// An error in parsing a PSBT, or in carrying out one of its roles.
///
/// Errors are grouped by when they occur. Parsing errors mean the data isn't a valid PSBT; the others mean a role
/// can't do what was asked with this PSBT. Errors about one field name it with a ``PartiallySignedTransaction/Field``,
/// which says which map the field is in and its key type:
///
/// ```swift
/// do {
///     let psbt = try PartiallySignedTransaction(data)
/// } catch .invalidValue(.input(.redeemScript)) {
///     // An input's redeem script isn't a script.
/// } catch {
///     // Another error.
/// }
/// ```
public enum PartiallySignedTransactionError: Error, Equatable, Sendable {
    // MARK: Parsing

    /// Text that isn't base64.
    case invalidBase64
    /// The data doesn't start with the PSBT magic bytes, `psbt` followed by `0xff`.
    case invalidPrefix
    /// The global map is missing, or one of its records is malformed.
    case invalidGlobalMap
    /// There are fewer input maps than inputs, or one of their records is malformed.
    case invalidInputMaps
    /// There are fewer output maps than outputs, or one of their records is malformed.
    case invalidOutputMaps
    /// There are bytes after the last output map.
    case extraDataAfterOutputMaps
    /// A map has two records with the same key.
    case duplicateKey
    /// A field whose key data isn't what its type allows: data where there must be none, or a public key, extended
    /// public key, control block or proprietary key that isn't valid.
    case invalidKey(PartiallySignedTransaction.Field)
    /// A field whose value isn't in its type's format, as a script that doesn't parse or a value with bytes left
    /// over.
    case invalidValue(PartiallySignedTransaction.Field)
    /// A hash preimage that doesn't hash to the hash in its key.
    case hashPreimageMismatch
    /// A `PSBT_GLOBAL_VERSION` other than 0 or 2.
    case unsupportedVersion
    /// A field the PSBT's version excludes: a version 2 field in a version 0 PSBT, or an unsigned transaction in a
    /// version 2 one.
    case excludedField
    /// A version 0 PSBT without an unsigned transaction.
    case missingUnsignedTransaction
    /// A version 2 PSBT without a transaction version.
    case missingTransactionVersion
    /// A version 2 PSBT without an input count.
    case missingInputCount
    /// A version 2 PSBT without an output count.
    case missingOutputCount
    /// A version 2 input without the ID of the transaction it spends from.
    case missingPreviousTransactionID
    /// A version 2 input without the index of the output it spends.
    case missingOutputIndex
    /// A version 2 output without an amount.
    case missingOutputAmount
    /// A version 2 output without a script.
    case missingOutputScript
    /// A required time-based lock time under 500,000,000, or a required height-based lock time of 0 or of
    /// 500,000,000 or more.
    case invalidRequiredLocktime

    // MARK: Creator and constructor

    /// An unsigned transaction with an input that has a script signature.
    case unsignedTransactionHasScriptSig
    /// An unsigned transaction with an input that has a witness.
    case unsignedTransactionHasWitness
    /// A transaction version under 2 for a PSBT whose inputs or outputs may be added or removed.
    case transactionVersionTooLow
    /// An operation only version 2 PSBTs allow, as adding an input or setting its sequence.
    case requiresVersion2
    /// The PSBT's ``PartiallySignedTransaction/modifiable`` flags don't let inputs be added or removed.
    case inputsNotModifiable
    /// The PSBT's ``PartiallySignedTransaction/modifiable`` flags don't let outputs be added or removed.
    case outputsNotModifiable
    /// The change would change the lock time that inputs are already signed with.
    case locktimeChangesSignedInputs
    /// The change would move the input of a `SIGHASH_SINGLE` signature, or the output it signs.
    case sighashSinglePairChanged
    /// The inputs require lock times of different kinds, a time and a block height, so the transaction can have no
    /// lock time that satisfies them all.
    case indeterminateLocktime
    /// A version 2 PSBT with required lock times can't become a version 0 PSBT, which has no field for them.
    case requiredLocktimesInV0

    // MARK: Updater

    /// A descriptor with a key that doesn't stand for a single public key, as a ranged key before it's derived.
    case descriptorNotDefinite
    /// A descriptor for a different script than the one of the output.
    case descriptorMismatch

    // MARK: Signer

    /// Neither the output the input spends nor the transaction it's in is known.
    case missingPreviousOutput
    /// The input spends a segwit output but has only its previous transaction, not the output itself.
    case missingWitnessPreviousOutput
    /// The input's previous transaction isn't the one it spends from.
    case transactionIDMismatch
    /// The input's previous transaction has no output at the index the input spends.
    case previousTransactionMissingOutput
    /// The input's witness previous output isn't its previous transaction's output at that index.
    case witnessPreviousOutputMismatch
    /// The input spends a pay-to-script-hash output but has no redeem script.
    case missingRedeemScript
    /// The input's redeem script doesn't hash to the one the output it spends commits to.
    case wrongRedeemScript
    /// The input spends a pay-to-witness-script-hash output but has no witness script.
    case missingWitnessScript
    /// The input's witness script doesn't hash to the one the output it spends commits to.
    case wrongWitnessScript
    /// The input has a witness previous output that isn't a segwit output.
    case nonSegwitPreviousOutput
    /// The input's sighash type isn't one its kind of signature can have, as `SIGHASH_DEFAULT` for an ECDSA
    /// signature.
    case unsupportedSighashType
    /// The input's sighash type isn't one the signer allows.
    case sighashTypeNotAllowed
    /// A taproot input's sighash type is `SIGHASH_SINGLE`, and the transaction has no output at the input's index,
    /// so there's nothing to sign (BIP341).
    case noOutputForSighashSingle
    /// An amount an input spends or an output pays, or what they add up to, is negative or more than 21 million
    /// bitcoin.
    case amountOutOfRange

    // MARK: Combiner

    /// The PSBTs are of different transactions, or of different versions.
    case combiningDifferentTransactions
    /// Both PSBTs have the field, with different values; `nil` for a field of a type this implementation doesn't
    /// know.
    case combiningConflictingValues(PartiallySignedTransaction.Field?)

    // MARK: Extractor

    /// The input at this index has no final script signature or witness yet.
    case unfinalizedInput(Int)
}

extension PartiallySignedTransaction {
    /// A field of a PSBT: the map it's in and its key type.
    public enum Field: Hashable, Sendable {
        /// A field of the global map.
        case global(KeyType)
        /// A field of an input map.
        case input(Input.KeyType)
        /// A field of an output map.
        case output(Output.KeyType)
    }
}

extension PartiallySignedTransactionError: CustomStringConvertible {
    /// The error in a phrase, naming the field it's about: "invalid value of PSBT_IN_REDEEM_SCRIPT".
    public var description: String {
        switch self {
        // Parsing
        case .invalidBase64: "the text isn't base64"
        case .invalidPrefix: "the data doesn't start with the PSBT magic bytes"
        case .invalidGlobalMap: "the global map is missing or malformed"
        case .invalidInputMaps: "input maps are missing or malformed"
        case .invalidOutputMaps: "output maps are missing or malformed"
        case .extraDataAfterOutputMaps: "there's data after the last output map"
        case .duplicateKey: "a map has two records with the same key"
        case .invalidKey(let field): "invalid key data of \(field)"
        case .invalidValue(let field): "invalid value of \(field)"
        case .hashPreimageMismatch: "a hash preimage doesn't hash to its key's hash"
        case .unsupportedVersion: "the PSBT's version isn't 0 or 2"
        case .excludedField: "a field the PSBT's version excludes"
        case .missingUnsignedTransaction: "a version 0 PSBT without PSBT_GLOBAL_UNSIGNED_TX"
        case .missingTransactionVersion: "a version 2 PSBT without PSBT_GLOBAL_TX_VERSION"
        case .missingInputCount: "a version 2 PSBT without PSBT_GLOBAL_INPUT_COUNT"
        case .missingOutputCount: "a version 2 PSBT without PSBT_GLOBAL_OUTPUT_COUNT"
        case .missingPreviousTransactionID: "a version 2 input without PSBT_IN_PREVIOUS_TXID"
        case .missingOutputIndex: "a version 2 input without PSBT_IN_OUTPUT_INDEX"
        case .missingOutputAmount: "a version 2 output without PSBT_OUT_AMOUNT"
        case .missingOutputScript: "a version 2 output without PSBT_OUT_SCRIPT"
        case .invalidRequiredLocktime: "a required lock time out of its kind's range"
        // Creator and constructor
        case .unsignedTransactionHasScriptSig: "an unsigned transaction's input has a script signature"
        case .unsignedTransactionHasWitness: "an unsigned transaction's input has a witness"
        case .transactionVersionTooLow: "a transaction version under 2 for a modifiable PSBT"
        case .requiresVersion2: "the operation needs a version 2 PSBT"
        case .inputsNotModifiable: "the PSBT's inputs can't be added or removed"
        case .outputsNotModifiable: "the PSBT's outputs can't be added or removed"
        case .locktimeChangesSignedInputs: "the change would change the lock time of signed inputs"
        case .sighashSinglePairChanged: "the change would move the input or output of a SIGHASH_SINGLE signature"
        case .indeterminateLocktime: "the inputs require lock times of different kinds"
        case .requiredLocktimesInV0: "a version 0 PSBT can't have required lock times"
        // Updater
        case .descriptorNotDefinite: "the descriptor has a key that isn't a single public key"
        case .descriptorMismatch: "the descriptor isn't of the output's script"
        // Signer
        case .missingPreviousOutput: "the output the input spends is unknown"
        case .missingWitnessPreviousOutput: "a segwit input without PSBT_IN_WITNESS_UTXO"
        case .transactionIDMismatch: "the input's previous transaction isn't the one it spends from"
        case .previousTransactionMissingOutput: "the input's previous transaction has no output at the input's index"
        case .witnessPreviousOutputMismatch: "the input's witness previous output isn't its previous transaction's"
        case .missingRedeemScript: "a pay-to-script-hash input without PSBT_IN_REDEEM_SCRIPT"
        case .wrongRedeemScript: "the input's redeem script isn't the one the output commits to"
        case .missingWitnessScript: "a pay-to-witness-script-hash input without PSBT_IN_WITNESS_SCRIPT"
        case .wrongWitnessScript: "the input's witness script isn't the one the output commits to"
        case .nonSegwitPreviousOutput: "the input's witness previous output isn't a segwit output"
        case .unsupportedSighashType: "the input's sighash type isn't one its signatures can have"
        case .sighashTypeNotAllowed: "the input's sighash type isn't one the signer allows"
        case .noOutputForSighashSingle: "the input's sighash type is SIGHASH_SINGLE and it has no matching output"
        case .amountOutOfRange: "an amount is negative or more than 21 million bitcoin"
        // Combiner
        case .combiningDifferentTransactions: "the PSBTs are of different transactions or versions"
        case .combiningConflictingValues(let field?): "the PSBTs have different values of \(field)"
        case .combiningConflictingValues(nil): "the PSBTs have different values of an unknown field"
        // Extractor
        case .unfinalizedInput(let i): "input \(i) isn't finalized"
        }
    }
}

extension PartiallySignedTransaction.Field: CustomStringConvertible {
    /// The field's name in its BIP, as `PSBT_IN_REDEEM_SCRIPT`.
    public var description: String {
        switch self {
        case .global(let type): type.description
        case .input(let type): type.description
        case .output(let type): type.description
        }
    }
}
