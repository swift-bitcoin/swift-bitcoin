/// An error from running a script, alone with ``Script/run(_:tx:input:prevouts:stack:sigVersion:)`` or as part of
/// ``Transaction/verifyScripts(prevouts:config:)``.
///
/// Most cases match a Bitcoin Core `ScriptError`.
public enum ScriptError: Error, Equatable, Sendable {
    /// An `OP_ELSE` or `OP_ENDIF` without an `OP_IF`, or an `OP_IF` without an `OP_ENDIF`.
    case malformedIfElseEndIf

    /// An operation needs more stack items than there are.
    case missingStackArgument

    /// `OP_FROMALTSTACK` with an empty alternate stack.
    case missingAltStackArgument

    /// `OP_CHECKMULTISIG` needs more stack items than there are, for its counts, keys, signatures and dummy element.
    case missingMultisigArgument

    /// An input script with an operation other than a push, where only pushes are allowed (BIP16, BIP62).
    case nonPushOnlyScript

    /// `OP_PICK` or `OP_ROLL` with an index outside the stack.
    case invalidStackOperation

    /// An unknown opcode or an operation with no encoding ran, or the script's tail doesn't parse — such as a push
    /// announcing more data than follows it.
    case unknownOperation

    /// A disabled opcode, like `OP_CAT`, appears in the script, even if it doesn't run.
    case disabledOperation

    /// A number operand longer than 4 bytes, or a result out of range.
    case numberOverflow

    /// A number operand encoded as negative zero, with ``ScriptConfig/minimalData`` (BIP62 rule 4).
    case negativeZero

    /// A number operand with needless zero padding, with ``ScriptConfig/minimalData`` (BIP62 rule 4).
    case zeroPaddedNumber

    /// Data pushed with a larger opcode than needed, with ``ScriptConfig/minimalData`` (BIP62 rule 3).
    case nonMinimalPush

    /// An `OP_IF` or `OP_NOTIF` argument other than empty or `1`, in segwit v0 with ``ScriptConfig/minimalIf`` or in
    /// tapscript.
    case nonMinimalBoolean

    /// An ECDSA signature with a high S value, with ``ScriptConfig/lowS`` (BIP146).
    case nonLowSSignature

    /// A public key that's neither compressed nor uncompressed, with ``ScriptConfig/strictEncoding``, or not compressed
    /// in segwit v0 with ``ScriptConfig/witnessCompressedPubkey``.
    case invalidPublicKeyEncoding

    /// An ECDSA signature that isn't strict DER (BIP66).
    case invalidSignatureEncoding

    /// A signature with an undefined sighash type, with ``ScriptConfig/strictEncoding``.
    case undefinedSighashType

    /// `OP_CHECKMULTISIG`'s dummy element isn't empty, with ``ScriptConfig/nullDummy`` (BIP147).
    case dummyValueNotNull

    /// An `OP_CHECKLOCKTIMEVERIFY` argument that's negative, too long or out of the lock time range.
    case invalidLocktimeArgument

    /// `OP_CHECKLOCKTIMEVERIFY` with a block height later than the transaction's lock time.
    case lockTimeHeightEarly

    /// `OP_CHECKLOCKTIMEVERIFY` with a time later than the transaction's lock time.
    case lockTimeSecondsEarly

    /// `OP_CHECKLOCKTIMEVERIFY` with a block height where the transaction's lock time is a time, or the other way
    /// round.
    case invalidLocktime

    /// An `OP_CHECKSEQUENCEVERIFY` argument that's negative or too long.
    case invalidSequenceArgument

    /// `OP_CHECKSEQUENCEVERIFY` with more blocks than the input's relative lock time.
    case sequenceHeightEarly

    /// `OP_CHECKSEQUENCEVERIFY` with more time than the input's relative lock time.
    case sequenceSecondsEarly

    /// `OP_CHECKSEQUENCEVERIFY` in blocks where the input's relative lock time is in time, or the other way round.
    case invalidSequence

    /// `OP_CHECKLOCKTIMEVERIFY` in an input with a final sequence, which disables the transaction's lock time.
    case inputSequenceFinal

    /// A native segwit input with an input script.
    case scriptSigNotEmpty

    /// A witness on an input whose previous output isn't a witness program (BIP141).
    case unexpectedWitness

    /// The script ended with false on the stack, or a witness script with other than one true item.
    case falseReturned

    /// A P2SH-wrapped segwit input whose input script pushes more than the redeem script.
    case scriptSigTooManyPushes

    /// More than one item left on the stack, with ``ScriptConfig/cleanStack``.
    case uncleanStack

    /// A P2WSH witness script that doesn't hash to the output's program.
    case wrongWitnessScriptHash

    /// A segwit v0 program that's neither 20 nor 32 bytes.
    case witnessProgramWrongLength

    /// A witness program of an unknown version, with ``ScriptConfig/discourageUpgradableWitnessProgram``.
    case disallowedWitnessVersion

    /// A signature found in the script it's checked against, with ``ScriptConfig/constantScriptCode``.
    case nonConstantScript

    /// A failed signature check with a non-empty signature, with ``ScriptConfig/nullFail`` (BIP146).
    case signatureNotEmpty

    /// `OP_CHECKMULTISIG` or `OP_CHECKMULTISIGVERIFY` in a tapscript (BIP342).
    case tapscriptCheckMultisigDisabled

    /// A Schnorr signature that isn't valid for its key and the transaction.
    case invalidSchnorrSignature

    /// A Schnorr signature that's neither 64 nor 65 bytes, or 65 bytes with a `SIGHASH_DEFAULT` byte.
    case invalidSchnorrSignatureFormat

    /// A Schnorr signature with an undefined sighash type, or `SIGHASH_SINGLE` without a matching output.
    case invalidSchnorrSighashType

    /// A control block with a length other than 33 plus a multiple of 32 bytes, up to 128 levels.
    case invalidTapscriptControlBlock

    /// A control block whose internal key isn't on the curve.
    case invalidTaprootPublicKey

    /// A control block that doesn't commit the leaf to the output key.
    case invalidTaprootTweak

    /// A taproot input with an empty witness.
    case missingTaprootWitness

    /// A taproot leaf of an unknown version, with ``ScriptConfig/discourageUpgradableTaprootVersion``.
    case disallowedTaprootVersion

    /// An `OP_SUCCESSx` in a tapscript, with ``ScriptConfig/discourageOpSuccess``.
    case disallowedOpSuccess

    /// A tapscript public key of an unknown type, with ``ScriptConfig/discourageUpgradablePubkeyType``.
    case disallowsPublicKeyType

    /// A tapscript checks more signatures than its witness size allows (BIP342).
    case sigopBudgetExceeded

    /// A witness with too many items to start with: other than 2 for P2WPKH, more than 1,000 for a witness script or
    /// tapscript.
    case initialStackLimitExceeded

    /// More than 1,000 items on the stack and alternate stack together.
    case stacksLimitExceeded

    /// A witness item over 520 bytes.
    case initialStackMaxElementSizeExceeded

    /// A pushed item over 520 bytes.
    case stackMaxElementSizeExceeded

    /// A legacy or segwit v0 script over 10,000 bytes.
    case scriptSizeLimitExceeded

    /// A legacy or segwit v0 script with more than 201 non-push operations, counting multisig keys.
    case operationsLimitExceeded

    /// A multisig key count that's negative or over 20.
    case maxPublicKeysExceeded

    /// A multisig's signature count is negative or larger than its key count.
    case invalidSignatureCount

    /// A tapscript signature check with an empty public key.
    case emptyPublicKey

    /// An `OP_NOPx` reserved for upgrades ran, with ``ScriptConfig/discourageUpgradableNoOps``.
    case disallowedNoOp

    /// An `OP_CHECKSIGADD` number operand longer than 4 bytes.
    case invalidCheckSigAddArgument

    /// `OP_CHECKSEQUENCEVERIFY` in a version 1 transaction, which has no relative lock times.
    case minimumTxVersionRequired

    /// `OP_CHECKSEQUENCEVERIFY` in an input whose sequence disables its relative lock time.
    case sequenceLocktimeDisabled

    /// A P2WSH output is spent with an empty witness, so there's no witness script.
    case missingWitness

    /// The previous outputs don't match the transaction's inputs one to one, or the input index is out of range.
    case prevoutsMismatch
}
