import Crypto

package import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.Amount
public import struct BitcoinBase.ControlBlock
public import struct BitcoinBase.Outpoint
public import struct BitcoinBase.Script
public import struct BitcoinBase.ScriptBool // Internal
public import struct BitcoinBase.SighashType
public import struct BitcoinBase.TapLeafHash
public import struct BitcoinBase.TapNodeHash
public import enum BitcoinBase.TapscriptTree
public import struct BitcoinBase.Transaction
public import struct BitcoinBase.TransactionIdentifier
public import struct BitcoinBase.TransactionOutput
public import enum BitcoinCrypto.Base64 // Internal
public import typealias BitcoinCrypto.BinaryCodable
public import protocol BitcoinCrypto.BinaryDecodable // Internal
public import struct BitcoinCrypto.BinarySizeCounter
public import struct BitcoinCrypto.ECDSASignature
public import typealias BitcoinCrypto.Hash160 // Internal
public import struct BitcoinCrypto.PublicKey
public import typealias BitcoinCrypto.RIPEMD160 // Internal
public import typealias BitcoinCrypto.SHA256 // Internal
public import struct BitcoinCrypto.SHA256d // Internal
public import struct BitcoinCrypto.SchnorrSignature
public import struct BitcoinCrypto.SecretKey
public import struct BitcoinCrypto.VarInt // Internal
public import struct BitcoinWallet.DerivationPath
public import struct BitcoinWallet.ExtendedKey

typealias KeyedValues = [PSBTMap.Key: [UInt8]]

/// A partially signed Bitcoin transaction (PSBT): a transaction together with what its signers need to sign it.
///
/// A PSBT carries an unsigned transaction from wallet to wallet until it has every signature it needs. Each
/// participant plays one or more roles, defined by [BIP174](https://github.com/bitcoin/bips/blob/master/bip-0174.mediawiki):
///
/// - term Creator: Makes the PSBT, from an unsigned transaction with ``init(_:)-(Transaction)`` or, for a version 2
///   PSBT, with ``init(transactionVersion:fallbackLocktime:modifiable:ins:outs:)``.
/// - term Constructor: Adds and removes the inputs and outputs of a version 2 PSBT, with ``appendInput(_:)``,
///   ``appendOutput(_:)``, ``removeInput(at:)`` and ``removeOutput(at:)``.
/// - term Updater: Adds what signers need to know about each input, such as the output it spends and its scripts,
///   through ``subscript(input:)`` and ``subscript(output:)``, or from a descriptor with ``update(input:with:)``.
/// - term Signer: Signs the inputs it has keys for, with ``sign(input:using:allowing:)``.
/// - term Combiner: Merges PSBTs that different signers signed, with ``combine(with:onConflict:)``.
/// - term Input finalizer: Turns each input's signatures into its final script signature and witness, with
///   ``finalize(allowMalleable:)``.
/// - term Transaction extractor: Takes the signed transaction out, ready to broadcast, with
///   ``extractTransaction()``.
///
/// ```swift
/// var psbt = try PartiallySignedTransaction(unsignedTransaction)   // Creator
/// psbt[input: 0].witnessPreviousOutput = previousOutput                    // Updater
/// try psbt.sign(input: 0, using: secretKey)                         // Signer
/// psbt.finalize()                                                   // Input finalizer
/// let transaction = try psbt.extractTransaction()                   // Transaction extractor
/// ```
///
/// PSBTs travel between participants serialized: as bytes with ``serialized`` and ``init(_:)-(Collection<UInt8>)``, or as text
/// with ``base64`` and ``init(base64:)``.
///
/// ### Versions
///
/// A version 0 PSBT holds its unsigned transaction whole, so its inputs and outputs are fixed once created. A
/// version 2 PSBT ([BIP370](https://github.com/bitcoin/bips/blob/master/bip-0370.mediawiki)) keeps each input's
/// outpoint and sequence, and each output's amount and script, in their own maps instead, which lets constructors
/// add inputs and outputs as its ``modifiable`` flags allow. Both versions are the same type: ``version`` tells
/// them apart, and ``convert(to:)`` converts between them.
///
/// ### Fields
///
/// A PSBT is a global map and one map for each input and output, made of key-value records called fields. The
/// type of each field has a property here, in ``Input`` or in ``Output``; fields of types this implementation
/// doesn't know are kept as they are, and can be read in ``unknownFields``. Fields of the transaction itself, as an
/// input's outpoint or an output's amount, can't be changed through the maps: creators and constructors set
/// them, and updaters set version 2 sequences with ``setSequence(_:ofInput:)``.
public struct PartiallySignedTransaction: Equatable, Sendable, BinaryCodable {
    /// An input's map: the input, and what signers and finalizers need to spend the output it spends.
    ///
    /// Read and change an input's map through the PSBT's ``PartiallySignedTransaction/subscript(input:)``. Most
    /// fields are set by updaters, which tell signers what the input spends and how; signers add signatures, and
    /// the finalizer turns them into ``finalScriptSig`` and ``finalScriptWitness``.
    public struct Input: Equatable, Sendable {
        /// Creates an input map, to add to a version 2 PSBT with ``PartiallySignedTransaction/appendInput(_:)``.
        ///
        /// Each parameter sets the property of the same name; only `outpoint` is required. A version 0 PSBT's
        /// input maps come from its unsigned transaction instead.
        public init(
            outpoint: Outpoint,
            sequence: Transaction.Input.Sequence? = nil,
            requiredTimeLocktime: Transaction.Locktime? = nil,
            requiredHeightLocktime: Transaction.Locktime? = nil,
            previousTransaction: Transaction? = nil,
            witnessPreviousOutput: TransactionOutput? = nil,
            partialSignatures: [PublicKey: ECDSASignature.Extended] = [:],
            sighashType: SighashType? = nil,
            redeemScript: Script? = nil,
            witnessScript: Script? = nil,
            derivationPaths: [PublicKey: DerivationPath] = [:],
            finalScriptSig: Script? = nil,
            finalScriptWitness: Transaction.Witness? = nil,
            ripemd160Preimages: Set<[UInt8]> = [],
            sha256Preimages: Set<[UInt8]> = [],
            hash160Preimages: Set<[UInt8]> = [],
            hash256Preimages: Set<[UInt8]> = [],
            tapKeySignature: SchnorrSignature.Extended? = nil,
            tapScriptSignatures: [TapScriptSignatureKey: SchnorrSignature.Extended] = [:],
            tapLeafScripts: [ControlBlock: TapscriptTree.Leaf] = [:],
            tapDerivationPaths: [PublicKey: TapKeySource] = [:],
            tapInternalKey: PublicKey? = nil,
            tapMerkleRoot: TapNodeHash? = nil,
            proprietaryFields: [ProprietaryKey: [UInt8]] = [:]
        ) {
            self.outpoint = outpoint
            self.sequence = sequence
            self.requiredTimeLocktime = requiredTimeLocktime
            self.requiredHeightLocktime = requiredHeightLocktime
            self.tapKeySignature = tapKeySignature
            self.tapScriptSignatures = tapScriptSignatures
            self.tapLeafScripts = tapLeafScripts
            self.tapDerivationPaths = tapDerivationPaths
            self.tapInternalKey = tapInternalKey
            self.tapMerkleRoot = tapMerkleRoot
            self.previousTransaction = previousTransaction
            self.witnessPreviousOutput = witnessPreviousOutput
            self.partialSignatures = partialSignatures
            self.sighashType = sighashType
            self.redeemScript = redeemScript
            self.witnessScript = witnessScript
            self.derivationPaths = derivationPaths
            self.finalScriptSig = finalScriptSig
            self.finalScriptWitness = finalScriptWitness
            self.ripemd160Preimages = ripemd160Preimages
            self.sha256Preimages = sha256Preimages
            self.hash160Preimages = hash160Preimages
            self.hash256Preimages = hash256Preimages
            self.proprietaryFields = proprietaryFields
            additionalTypes = [:]
        }

        /// Parses the input map of `txIn` in a v0 PSBT, or of a v2 PSBT's input when `txIn` is `nil`.
        init(parsing input: inout ParserSpan, spending txIn: Transaction.Input?) throws(PartiallySignedTransactionError)
        {
            let map: PSBTMap
            do throws(PSBTMapError) {
                map = try .init(parsing: &input, format: nil)
            } catch .duplicateKey {
                throw .duplicateKey
            } catch {
                throw .invalidInputMaps
            }
            try self.init(from: map, spending: txIn)
        }

        init(from map: PSBTMap, spending txIn: Transaction.Input?) throws(PartiallySignedTransactionError) {
            var previousTxID = [UInt8]?.none
            var outputIndex = [UInt8]?.none
            var sequence = Transaction.Input.Sequence?.none
            var requiredTimeLocktime = Transaction.Locktime?.none
            var requiredHeightLocktime = Transaction.Locktime?.none

            var previousTransaction = Transaction?.none
            var witnessPreviousOutput = TransactionOutput?.none

            var partialSignatures = [PublicKey: ECDSASignature.Extended]()
            var sighashType = SighashType?.none

            var redeemScript = Script?.none
            var witnessScript = Script?.none

            var derivationPaths = [PublicKey: DerivationPath]()

            var finalScriptSig = Script?.none
            var finalScriptWitness = Transaction.Witness?.none

            var ripemd160Preimages = Set<[UInt8]>()
            var sha256Preimages = Set<[UInt8]>()
            var hash160Preimages = Set<[UInt8]>()
            var hash256Preimages = Set<[UInt8]>()

            var tapKeySignature = SchnorrSignature.Extended?.none
            var tapScriptSignatures = [TapScriptSignatureKey: SchnorrSignature.Extended]()
            var tapLeafScripts = [ControlBlock: TapscriptTree.Leaf]()
            var tapDerivationPaths = [PublicKey: TapKeySource]()
            var tapInternalKey = PublicKey?.none
            var tapMerkleRoot = TapNodeHash?.none

            var proprietaryFields: [ProprietaryKey: [UInt8]] = [:]
            var additionalTypes: KeyedValues = [:]

            for (k, v) in map.entries {
                switch k.type {
                case PartiallySignedTransaction.Input.KeyType.previousTransaction.rawValue:
                    guard k.data.isEmpty else {
                        throw .invalidKey(.input(.previousTransaction))
                    }
                    guard let tx = PartiallySignedTransaction.decode(Transaction.self, v) else {
                        throw .invalidValue(.input(.previousTransaction))
                    }
                    previousTransaction = tx
                case PartiallySignedTransaction.Input.KeyType.witnessPreviousOutput.rawValue:
                    guard k.data.isEmpty else {
                        throw .invalidKey(.input(.witnessPreviousOutput))
                    }
                    guard let out = PartiallySignedTransaction.decode(TransactionOutput.self, v) else {
                        throw .invalidValue(.input(.witnessPreviousOutput))
                    }
                    witnessPreviousOutput = out
                case PartiallySignedTransaction.Input.KeyType.partialSignature.rawValue:
                    guard let pubkey = PublicKey(k.data) else {
                        throw .invalidKey(.input(.partialSignature))
                    }
                    guard let sig = ECDSASignature.Extended(v) else {
                        throw .invalidValue(.input(.partialSignature))
                    }
                    partialSignatures[pubkey] = sig
                case PartiallySignedTransaction.Input.KeyType.sighashType.rawValue:
                    guard k.data.isEmpty else {
                        throw .invalidKey(.input(.sighashType))
                    }
                    // Any 32-bit value: whether a signer can use it is the signer's to decide.
                    guard v.count == 4 else { throw .invalidValue(.input(.sighashType)) }
                    sighashType = SighashType(rawValue: v.reversed().reduce(0) { $0 << 8 | UInt32($1) })
                case PartiallySignedTransaction.Input.KeyType.redeemScript.rawValue:
                    guard k.data.isEmpty else {
                        throw .invalidKey(.input(.redeemScript))
                    }
                    guard let script = try? Script(v) else {
                        throw .invalidValue(.input(.redeemScript))
                    }
                    redeemScript = script
                case PartiallySignedTransaction.Input.KeyType.witnessScript.rawValue:
                    guard k.data.isEmpty else {
                        throw .invalidKey(.input(.witnessScript))
                    }
                    guard let script = try? Script(v) else {
                        throw .invalidValue(.input(.witnessScript))
                    }
                    witnessScript = script
                case PartiallySignedTransaction.Input.KeyType.derivationPath.rawValue:
                    guard let pubkey = PublicKey(k.data) else {
                        throw .invalidKey(.input(.derivationPath))
                    }
                    guard let path = try? DerivationPath(v) else {
                        throw .invalidValue(.input(.derivationPath))
                    }
                    derivationPaths[pubkey] = path
                case PartiallySignedTransaction.Input.KeyType.finalScriptSig.rawValue:
                    guard k.data.isEmpty else {
                        throw .invalidKey(.input(.finalScriptSig))
                    }
                    guard let script = try? Script(v) else {
                        throw .invalidValue(.input(.finalScriptSig))
                    }
                    finalScriptSig = script
                case PartiallySignedTransaction.Input.KeyType.finalScriptWitness.rawValue:
                    guard k.data.isEmpty else {
                        throw .invalidKey(.input(.finalScriptWitness))
                    }
                    guard let script = PartiallySignedTransaction.decode(Transaction.Witness.self, v) else {
                        throw .invalidValue(.input(.finalScriptWitness))
                    }
                    finalScriptWitness = script
                case PartiallySignedTransaction.Input.KeyType.ripemd160Preimage.rawValue:
                    let hash = k.data
                    let preimage = v
                    guard RIPEMD160.hash(data: preimage).elementsEqual(hash) else {
                        throw .hashPreimageMismatch
                    }
                    ripemd160Preimages.insert(preimage)
                case PartiallySignedTransaction.Input.KeyType.sha256Preimage.rawValue:
                    let hash = k.data
                    let preimage = v
                    guard SHA256.hash(data: preimage).elementsEqual(hash) else {
                        throw .hashPreimageMismatch
                    }
                    sha256Preimages.insert(preimage)
                case PartiallySignedTransaction.Input.KeyType.hash160Preimage.rawValue:
                    let hash = k.data
                    let preimage = v
                    guard Hash160.hash(data: preimage).elementsEqual(hash) else {
                        throw .hashPreimageMismatch
                    }
                    hash160Preimages.insert(preimage)
                case PartiallySignedTransaction.Input.KeyType.hash256Preimage.rawValue:
                    let hash = k.data
                    let preimage = v
                    guard SHA256d.hash(data: preimage).elementsEqual(hash) else {
                        throw .hashPreimageMismatch
                    }
                    hash256Preimages.insert(preimage)
                case PartiallySignedTransaction.Input.KeyType.tapKeySignature.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.input(.tapKeySignature)) }
                    guard let signature = SchnorrSignature.Extended(checking: v) else {
                        throw .invalidValue(.input(.tapKeySignature))
                    }
                    tapKeySignature = signature
                case PartiallySignedTransaction.Input.KeyType.tapScriptSignature.rawValue:
                    guard k.data.count == 64, let key = PublicKey(xOnly: Array(k.data.prefix(32))),
                        let leafHash = TapLeafHash(k.data.suffix(32))
                    else {
                        throw .invalidKey(.input(.tapScriptSignature))
                    }
                    guard let signature = SchnorrSignature.Extended(checking: v) else {
                        throw .invalidValue(.input(.tapScriptSignature))
                    }
                    tapScriptSignatures[.init(key: key, leafHash: leafHash)] = signature
                case PartiallySignedTransaction.Input.KeyType.tapLeafScript.rawValue:
                    guard let controlBlock = ControlBlock(k.data) else { throw .invalidKey(.input(.tapLeafScript)) }
                    // The script, then the leaf version, which the control block also has.
                    guard let version = v.last.map(Int.init), version == controlBlock.leafVersion,
                        let script = try? Script(Array(v.dropLast())),
                        let leaf = TapscriptTree.Leaf(script, version: version)
                    else { throw .invalidValue(.input(.tapLeafScript)) }
                    tapLeafScripts[controlBlock] = leaf
                case PartiallySignedTransaction.Input.KeyType.tapDerivationPath.rawValue:
                    guard let key = PublicKey(xOnly: k.data) else {
                        throw .invalidKey(.input(.tapDerivationPath))
                    }
                    guard let source = PartiallySignedTransaction.decodeTapKeySource(v) else {
                        throw .invalidValue(.input(.tapDerivationPath))
                    }
                    tapDerivationPaths[key] = source
                case PartiallySignedTransaction.Input.KeyType.tapInternalKey.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.input(.tapInternalKey)) }
                    guard let key = PublicKey(xOnly: v) else {
                        throw .invalidValue(.input(.tapInternalKey))
                    }
                    tapInternalKey = key
                case PartiallySignedTransaction.Input.KeyType.tapMerkleRoot.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.input(.tapMerkleRoot)) }
                    guard let merkleRoot = TapNodeHash(v) else { throw .invalidValue(.input(.tapMerkleRoot)) }
                    tapMerkleRoot = merkleRoot
                case PartiallySignedTransaction.Input.KeyType.previousTransactionID.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.input(.previousTransactionID)) }
                    guard v.count == 32 else { throw .invalidValue(.input(.previousTransactionID)) }
                    previousTxID = v
                case PartiallySignedTransaction.Input.KeyType.outputIndex.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.input(.outputIndex)) }
                    guard v.count == 4 else { throw .invalidValue(.input(.outputIndex)) }
                    outputIndex = v
                case PartiallySignedTransaction.Input.KeyType.sequence.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.input(.sequence)) }
                    guard let value = PartiallySignedTransaction.decode(Transaction.Input.Sequence.self, v) else {
                        throw .invalidValue(.input(.sequence))
                    }
                    sequence = value
                case PartiallySignedTransaction.Input.KeyType.requiredTimeLocktime.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.input(.requiredTimeLocktime)) }
                    guard let value = PartiallySignedTransaction.decode(Transaction.Locktime.self, v)
                    else {
                        throw .invalidValue(.input(.requiredTimeLocktime))
                    }
                    guard Self.isTimeLocktime(value) else { throw .invalidRequiredLocktime }
                    requiredTimeLocktime = value
                case PartiallySignedTransaction.Input.KeyType.requiredHeightLocktime.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.input(.requiredHeightLocktime)) }
                    guard let value = PartiallySignedTransaction.decode(Transaction.Locktime.self, v)
                    else {
                        throw .invalidValue(.input(.requiredHeightLocktime))
                    }
                    guard Self.isHeightLocktime(value) else { throw .invalidRequiredLocktime }
                    requiredHeightLocktime = value
                case PartiallySignedTransaction.Input.KeyType.proprietary.rawValue:
                    guard let key = try? ProprietarySuperKey(k.data) else { throw .invalidKey(.input(.proprietary)) }
                    proprietaryFields[ProprietaryKey(key)] = v
                default:
                    additionalTypes[k] = v
                }
            }

            if let txIn {
                // v0: the unsigned transaction has the input, and the map can't have v2 fields.
                guard
                    previousTxID == nil, outputIndex == nil, sequence == nil, requiredTimeLocktime == nil,
                    requiredHeightLocktime == nil
                else { throw .excludedField }
                outpoint = txIn.outpoint
                self.sequence = txIn.sequence
            } else {
                guard let previousTxID else { throw .missingPreviousTransactionID }
                guard let outputIndex else { throw .missingOutputIndex }
                // The outpoint's serialization is the txid followed by the output index.
                guard let outpoint = PartiallySignedTransaction.decode(Outpoint.self, previousTxID + outputIndex) else {
                    throw .invalidValue(.input(.outputIndex))
                }
                self.outpoint = outpoint
                self.sequence = sequence
            }
            self.requiredTimeLocktime = requiredTimeLocktime
            self.requiredHeightLocktime = requiredHeightLocktime
            self.previousTransaction = previousTransaction
            self.witnessPreviousOutput = witnessPreviousOutput
            self.partialSignatures = partialSignatures
            self.sighashType = sighashType
            self.redeemScript = redeemScript
            self.witnessScript = witnessScript
            self.derivationPaths = derivationPaths
            self.finalScriptSig = finalScriptSig
            self.finalScriptWitness = finalScriptWitness
            self.ripemd160Preimages = ripemd160Preimages
            self.sha256Preimages = sha256Preimages
            self.hash160Preimages = hash160Preimages
            self.hash256Preimages = hash256Preimages
            self.tapKeySignature = tapKeySignature
            self.tapScriptSignatures = tapScriptSignatures
            self.tapLeafScripts = tapLeafScripts
            self.tapDerivationPaths = tapDerivationPaths
            self.tapInternalKey = tapInternalKey
            self.tapMerkleRoot = tapMerkleRoot
            self.proprietaryFields = proprietaryFields
            self.additionalTypes = additionalTypes
        }

        // MARK: The input

        /// The output the input spends.
        ///
        /// In a version 0 PSBT it's the unsigned transaction's; in a version 2 PSBT, its `PSBT_IN_PREVIOUS_TXID` and
        /// `PSBT_IN_OUTPUT_INDEX` fields.
        public internal(set) var outpoint: Outpoint
        /// The input's sequence number, or `nil` for a final input (`0xffffffff`).
        ///
        /// In a version 0 PSBT it's the unsigned transaction's; in a version 2 PSBT, its `PSBT_IN_SEQUENCE` field,
        /// which updaters set with ``PartiallySignedTransaction/setSequence(_:ofInput:)``.
        public internal(set) var sequence: Transaction.Input.Sequence?
        /// The earliest time the input may be spent at, as a lock time of at least 500,000,000.
        ///
        /// A version 2 PSBT's `PSBT_IN_REQUIRED_TIME_LOCKTIME` field. The transaction's lock time is the latest the
        /// inputs require; see ``PartiallySignedTransaction/locktime``.
        public internal(set) var requiredTimeLocktime: Transaction.Locktime?
        /// The earliest block height the input may be spent at, as a lock time from 1 to 499,999,999.
        ///
        /// A version 2 PSBT's `PSBT_IN_REQUIRED_HEIGHT_LOCKTIME` field. The transaction's lock time is the latest
        /// the inputs require; see ``PartiallySignedTransaction/locktime``.
        public internal(set) var requiredHeightLocktime: Transaction.Locktime?

        // MARK: What the input spends

        /// The whole transaction whose output the input spends (`PSBT_IN_NON_WITNESS_UTXO`).
        ///
        /// Signers need it to sign an input that spends a legacy output, since its signature doesn't commit to the
        /// amount it spends. It's allowed for segwit outputs too, alongside ``witnessPreviousOutput``.
        public var previousTransaction: Transaction?
        /// The output the input spends, when it's a segwit output (`PSBT_IN_WITNESS_UTXO`).
        ///
        /// Signers of segwit and taproot inputs need it; taproot signers need it for every input of the
        /// transaction.
        public var witnessPreviousOutput: TransactionOutput?
        /// The redeem script, when the input spends a pay-to-script-hash output (`PSBT_IN_REDEEM_SCRIPT`).
        public var redeemScript: Script?
        /// The witness script, when the input spends a pay-to-witness-script-hash output (`PSBT_IN_WITNESS_SCRIPT`).
        public var witnessScript: Script?
        /// The BIP32 origins of the public keys that sign the input, by key (`PSBT_IN_BIP32_DERIVATION`).
        ///
        /// A signer derives its keys from these: the master key fingerprint and derivation path of each.
        public var derivationPaths: [PublicKey: DerivationPath]
        /// The sighash type the input's signatures must have (`PSBT_IN_SIGHASH_TYPE`), or `nil` for none.
        ///
        /// Without one, signers use `SIGHASH_ALL` for ECDSA signatures and `SIGHASH_DEFAULT` for Schnorr signatures.
        /// Signers sign only with the sighash types they allow; see
        /// ``PartiallySignedTransaction/sign(input:using:allowing:)``.
        public var sighashType: SighashType?

        // MARK: Signatures

        /// The ECDSA signatures of the input, by the public key of each (`PSBT_IN_PARTIAL_SIG`).
        public var partialSignatures: [PublicKey: ECDSASignature.Extended]
        /// The Schnorr signature for spending a taproot output by its key path (`PSBT_IN_TAP_KEY_SIG`).
        ///
        /// A signature without a sighash type is a `SIGHASH_DEFAULT` signature.
        public var tapKeySignature: SchnorrSignature.Extended?
        /// The Schnorr signatures for spending a taproot output by one of its leaves, by key and leaf
        /// (`PSBT_IN_TAP_SCRIPT_SIG`).
        public var tapScriptSignatures: [TapScriptSignatureKey: SchnorrSignature.Extended]

        // MARK: Taproot

        /// The leaves of the taproot output that the input may spend, by the control block of each
        /// (`PSBT_IN_TAP_LEAF_SCRIPT`).
        ///
        /// The parser checks that each leaf's version is its control block's; a leaf that you add should have
        /// it too.
        public var tapLeafScripts: [ControlBlock: TapscriptTree.Leaf]
        /// The BIP32 origins of the x-only keys that sign the input, by key (`PSBT_IN_TAP_BIP32_DERIVATION`).
        public var tapDerivationPaths: [PublicKey: TapKeySource]
        /// The internal key of the taproot output, as an x-only key (`PSBT_IN_TAP_INTERNAL_KEY`).
        ///
        /// A signer whose key it is signs the key path.
        public var tapInternalKey: PublicKey?
        /// The merkle root of the taproot output's script tree (`PSBT_IN_TAP_MERKLE_ROOT`).
        public var tapMerkleRoot: TapNodeHash?

        // MARK: Hash preimages

        /// Preimages of RIPEMD160 hashes that the input's script locks with (`PSBT_IN_RIPEMD160`).
        public var ripemd160Preimages: Set<[UInt8]>
        /// Preimages of SHA256 hashes that the input's script locks with (`PSBT_IN_SHA256`).
        public var sha256Preimages: Set<[UInt8]>
        /// Preimages of HASH160 hashes that the input's script locks with (`PSBT_IN_HASH160`).
        public var hash160Preimages: Set<[UInt8]>
        /// Preimages of HASH256 hashes that the input's script locks with (`PSBT_IN_HASH256`).
        public var hash256Preimages: Set<[UInt8]>

        // MARK: Finalized input

        /// The input's script signature, once finalized (`PSBT_IN_FINAL_SCRIPTSIG`).
        public var finalScriptSig: Script?
        /// The input's witness, once finalized (`PSBT_IN_FINAL_SCRIPTWITNESS`).
        public var finalScriptWitness: Transaction.Witness?

        // MARK: Other fields

        /// Proprietary fields, by key: identifier, subtype and key data (`PSBT_IN_PROPRIETARY`).
        public var proprietaryFields: [ProprietaryKey: [UInt8]]

        var additionalTypes: KeyedValues

        /// Whether the input has a signature, partial or in its final script signature or witness.
        var isSigned: Bool {
            !partialSignatures.isEmpty || tapKeySignature != nil || !tapScriptSignatures.isEmpty
                || finalScriptSig != nil
                || finalScriptWitness != nil
        }

        static func isTimeLocktime(_ locktime: Transaction.Locktime) -> Bool {
            locktime.rawValue32 >= Transaction.Locktime.minClock.rawValue32
        }

        static func isHeightLocktime(_ locktime: Transaction.Locktime) -> Bool {
            locktime.rawValue32 > 0 && locktime.rawValue32 < Transaction.Locktime.minClock.rawValue32
        }

        mutating func combine(with other: PartiallySignedTransaction.Input) {
            if sequence == nil { sequence = other.sequence }
            if requiredTimeLocktime == nil { requiredTimeLocktime = other.requiredTimeLocktime }
            if requiredHeightLocktime == nil { requiredHeightLocktime = other.requiredHeightLocktime }
            if previousTransaction == nil, let newValue = other.previousTransaction {
                previousTransaction = newValue
            }
            if witnessPreviousOutput == nil, let newValue = other.witnessPreviousOutput {
                witnessPreviousOutput = newValue
            }
            partialSignatures.merge(other.partialSignatures) { (current, _) in current }
            if sighashType == nil, let newValue = other.sighashType {
                sighashType = newValue
            }
            if redeemScript == nil, let newValue = other.redeemScript {
                redeemScript = newValue
            }
            if witnessScript == nil, let newValue = other.witnessScript {
                witnessScript = newValue
            }
            derivationPaths.merge(other.derivationPaths) { (current, _) in current }
            if finalScriptSig == nil, let newValue = other.finalScriptSig {
                finalScriptSig = newValue
            }
            if finalScriptWitness == nil, let newValue = other.finalScriptWitness {
                finalScriptWitness = newValue
            }
            for newValue in other.ripemd160Preimages {
                ripemd160Preimages.insert(newValue)
            }
            for newValue in other.sha256Preimages {
                sha256Preimages.insert(newValue)
            }
            for newValue in other.hash160Preimages {
                hash160Preimages.insert(newValue)
            }
            for newValue in other.hash256Preimages {
                hash256Preimages.insert(newValue)
            }
            if tapKeySignature == nil { tapKeySignature = other.tapKeySignature }
            tapScriptSignatures.merge(other.tapScriptSignatures) { (current, _) in current }
            tapLeafScripts.merge(other.tapLeafScripts) { (current, _) in current }
            tapDerivationPaths.merge(other.tapDerivationPaths) { (current, _) in current }
            if tapInternalKey == nil { tapInternalKey = other.tapInternalKey }
            if tapMerkleRoot == nil { tapMerkleRoot = other.tapMerkleRoot }
            proprietaryFields.merge(other.proprietaryFields) { (current, _) in current }
            additionalTypes.merge(other.additionalTypes) { (current, _) in current }
        }

        func map(_ version: Version) -> PSBTMap {
            var entries: KeyedValues = [:]
            if version == .v2 {
                let outpoint = outpoint.data // The txid followed by the output index.
                entries[.init(PartiallySignedTransaction.Input.KeyType.previousTransactionID)] = Array(
                    outpoint.prefix(32))
                entries[.init(PartiallySignedTransaction.Input.KeyType.outputIndex)] = Array(outpoint.suffix(4))
                if let sequence { entries[.init(PartiallySignedTransaction.Input.KeyType.sequence)] = sequence.data }
                if let requiredTimeLocktime {
                    entries[.init(PartiallySignedTransaction.Input.KeyType.requiredTimeLocktime)] =
                        requiredTimeLocktime.data
                }
                if let requiredHeightLocktime {
                    entries[.init(PartiallySignedTransaction.Input.KeyType.requiredHeightLocktime)] =
                        requiredHeightLocktime.data
                }
            }
            if let previousTransaction {
                entries[.init(PartiallySignedTransaction.Input.KeyType.previousTransaction)] = previousTransaction.data
            }
            if let witnessPreviousOutput {
                entries[.init(PartiallySignedTransaction.Input.KeyType.witnessPreviousOutput)] =
                    witnessPreviousOutput.data
            }
            for (k, s) in partialSignatures {
                entries[.init(PartiallySignedTransaction.Input.KeyType.partialSignature, data: k.data)] = s.serialized
            }
            if let sighashType {
                entries[.init(PartiallySignedTransaction.Input.KeyType.sighashType)] = (0..<4).map {
                    UInt8(truncatingIfNeeded: sighashType.rawValue >> (8 * $0))
                }
            }
            if let redeemScript {
                entries[.init(PartiallySignedTransaction.Input.KeyType.redeemScript)] = redeemScript.data
            }
            if let witnessScript {
                entries[.init(PartiallySignedTransaction.Input.KeyType.witnessScript)] = witnessScript.data
            }
            for (k, p) in derivationPaths {
                entries[.init(PartiallySignedTransaction.Input.KeyType.derivationPath, data: k.data)] = p.data
            }
            if let finalScriptSig {
                entries[.init(PartiallySignedTransaction.Input.KeyType.finalScriptSig)] = finalScriptSig.data
            }
            if let finalScriptWitness {
                entries[.init(PartiallySignedTransaction.Input.KeyType.finalScriptWitness)] = finalScriptWitness.data
            }
            for preimage in ripemd160Preimages {
                entries[
                    .init(
                        PartiallySignedTransaction.Input.KeyType.ripemd160Preimage,
                        data: [UInt8](RIPEMD160.hash(data: preimage)))] =
                    preimage
            }
            for preimage in sha256Preimages {
                entries[
                    .init(
                        PartiallySignedTransaction.Input.KeyType.sha256Preimage,
                        data: [UInt8](SHA256.hash(data: preimage)))] = preimage
            }
            for preimage in hash160Preimages {
                entries[
                    .init(
                        PartiallySignedTransaction.Input.KeyType.hash160Preimage,
                        data: [UInt8](Hash160.hash(data: preimage)))] = preimage
            }
            for preimage in hash256Preimages {
                entries[
                    .init(
                        PartiallySignedTransaction.Input.KeyType.hash256Preimage,
                        data: [UInt8](SHA256d.hash(data: preimage)))] = preimage
            }
            if let tapKeySignature {
                entries[.init(PartiallySignedTransaction.Input.KeyType.tapKeySignature)] = tapKeySignature.serialized
            }
            for (k, sig) in tapScriptSignatures {
                entries[
                    .init(
                        PartiallySignedTransaction.Input.KeyType.tapScriptSignature,
                        data: [UInt8](k.key.xOnlyData) + k.leafHash.bytes)] = sig.serialized
            }
            for (controlBlock, leaf) in tapLeafScripts {
                entries[.init(PartiallySignedTransaction.Input.KeyType.tapLeafScript, data: controlBlock.serialized)] =
                    leaf.script.data + [UInt8(leaf.version)]
            }
            for (k, source) in tapDerivationPaths {
                entries[.init(PartiallySignedTransaction.Input.KeyType.tapDerivationPath, data: [UInt8](k.xOnlyData))] =
                    PartiallySignedTransaction.encode(source)
            }
            if let tapInternalKey {
                entries[.init(PartiallySignedTransaction.Input.KeyType.tapInternalKey)] = [UInt8](
                    tapInternalKey.xOnlyData)
            }
            if let tapMerkleRoot {
                entries[.init(PartiallySignedTransaction.Input.KeyType.tapMerkleRoot)] = tapMerkleRoot.bytes
            }
            var proprietaryTypes: KeyedValues = [:]
            for (key, v) in proprietaryFields {
                let keyData = ProprietarySuperKey(key).data
                proprietaryTypes[.init(PartiallySignedTransaction.Input.KeyType.proprietary, data: keyData)] = v
            }
            entries.merge(proprietaryTypes) { lhs, _ in lhs }
            entries.merge(additionalTypes) { lhs, _ in lhs }
            return .init(entries: entries)
        }
    }

    /// An output's map: the output, and what wallets need to recognize it as theirs.
    ///
    /// Read and change an output's map through the PSBT's ``PartiallySignedTransaction/subscript(output:)``.
    /// Updaters describe outputs such as change, so signers can check where the funds go.
    public struct Output: Equatable, Sendable {
        /// Creates an output map, to add to a version 2 PSBT with ``PartiallySignedTransaction/appendOutput(_:)``.
        ///
        /// Each parameter sets the property of the same name. A version 0 PSBT's output maps come from its
        /// unsigned transaction instead.
        public init(
            value: Amount,
            script: Script,
            redeemScript: Script? = nil,
            witnessScript: Script? = nil,
            derivationPaths: [PublicKey: DerivationPath] = [:],
            tapInternalKey: PublicKey? = nil,
            tapTree: TapscriptTree? = nil,
            tapDerivationPaths: [PublicKey: TapKeySource] = [:],
            proprietaryFields: [ProprietaryKey: [UInt8]] = [:]
        ) {
            self.value = value
            self.script = script
            self.tapInternalKey = tapInternalKey
            self.tapTree = tapTree
            self.tapDerivationPaths = tapDerivationPaths
            self.redeemScript = redeemScript
            self.witnessScript = witnessScript
            self.derivationPaths = derivationPaths
            self.proprietaryFields = proprietaryFields
            additionalTypes = [:]
        }

        /// Parses the output map of `txOut` in a v0 PSBT, or of a v2 PSBT's output when `txOut` is `nil`.
        init(parsing input: inout ParserSpan, creating txOut: TransactionOutput?)
            throws(PartiallySignedTransactionError)
        {
            let map: PSBTMap
            do throws(PSBTMapError) {
                map = try .init(parsing: &input, format: nil)
            } catch .duplicateKey {
                throw .duplicateKey
            } catch {
                throw .invalidOutputMaps
            }
            try self.init(from: map, creating: txOut)
        }

        init(from map: PSBTMap, creating txOut: TransactionOutput?) throws(PartiallySignedTransactionError) {
            var value = Amount?.none
            var script = Script?.none
            var redeemScript = Script?.none
            var witnessScript = Script?.none

            var derivationPaths = [PublicKey: DerivationPath]()
            var tapInternalKey = PublicKey?.none
            var tapTree = TapscriptTree?.none
            var tapDerivationPaths = [PublicKey: TapKeySource]()

            var proprietaryFields: [ProprietaryKey: [UInt8]] = [:]
            var additionalTypes: KeyedValues = [:]
            for (k, v) in map.entries {
                switch k.type {
                case PartiallySignedTransaction.Output.KeyType.redeemScript.rawValue:
                    guard k.data.isEmpty else {
                        throw .invalidKey(.output(.redeemScript))
                    }
                    guard let script = try? Script(v) else {
                        throw .invalidValue(.output(.redeemScript))
                    }
                    redeemScript = script
                case PartiallySignedTransaction.Output.KeyType.witnessScript.rawValue:
                    guard k.data.isEmpty else {
                        throw .invalidKey(.output(.witnessScript))
                    }
                    guard let script = try? Script(v) else {
                        throw .invalidValue(.output(.witnessScript))
                    }
                    witnessScript = script
                case PartiallySignedTransaction.Output.KeyType.derivationPath.rawValue:
                    guard let pubkey = PublicKey(k.data) else {
                        throw .invalidKey(.output(.derivationPath))
                    }
                    guard let path = try? DerivationPath(v) else {
                        throw .invalidValue(.output(.derivationPath))
                    }
                    derivationPaths[pubkey] = path
                case PartiallySignedTransaction.Output.KeyType.tapInternalKey.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.output(.tapInternalKey)) }
                    guard let key = PublicKey(xOnly: v) else {
                        throw .invalidValue(.output(.tapInternalKey))
                    }
                    tapInternalKey = key
                case PartiallySignedTransaction.Output.KeyType.tapTree.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.output(.tapTree)) }
                    guard let tree = PartiallySignedTransaction.decodeTapTree(v) else {
                        throw .invalidValue(.output(.tapTree))
                    }
                    tapTree = tree
                case PartiallySignedTransaction.Output.KeyType.tapDerivationPath.rawValue:
                    guard let key = PublicKey(xOnly: k.data) else {
                        throw .invalidKey(.output(.tapDerivationPath))
                    }
                    guard let source = PartiallySignedTransaction.decodeTapKeySource(v) else {
                        throw .invalidValue(.output(.tapDerivationPath))
                    }
                    tapDerivationPaths[key] = source
                case PartiallySignedTransaction.Output.KeyType.amount.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.output(.amount)) }
                    guard v.count == 8 else { throw .invalidValue(.output(.amount)) }
                    value = Amount(rawValue: Int64(bitPattern: v.reversed().reduce(0) { $0 << 8 | UInt64($1) }))
                case PartiallySignedTransaction.Output.KeyType.script.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.output(.script)) }
                    guard let outputScript = try? Script(v) else { throw .invalidValue(.output(.script)) }
                    script = outputScript
                case PartiallySignedTransaction.Output.KeyType.proprietary.rawValue:
                    guard let key = try? ProprietarySuperKey(k.data) else { throw .invalidKey(.output(.proprietary)) }
                    proprietaryFields[ProprietaryKey(key)] = v
                default:
                    additionalTypes[k] = v
                }
            }
            if let txOut {
                // v0: the unsigned transaction has the output, and the map can't have v2 fields.
                guard value == nil, script == nil else { throw .excludedField }
                self.value = txOut.value
                self.script = txOut.script
            } else {
                guard let value else { throw .missingOutputAmount }
                guard let script else { throw .missingOutputScript }
                self.value = value
                self.script = script
            }
            self.redeemScript = redeemScript
            self.witnessScript = witnessScript
            self.derivationPaths = derivationPaths
            self.tapInternalKey = tapInternalKey
            self.tapTree = tapTree
            self.tapDerivationPaths = tapDerivationPaths
            self.proprietaryFields = proprietaryFields
            self.additionalTypes = additionalTypes
        }

        /// The output's amount, in satoshis.
        ///
        /// In a version 0 PSBT it's the unsigned transaction's; in a version 2 PSBT, its `PSBT_OUT_AMOUNT` field.
        public internal(set) var value: Amount
        /// The output's script.
        ///
        /// In a version 0 PSBT it's the unsigned transaction's; in a version 2 PSBT, its `PSBT_OUT_SCRIPT` field.
        public internal(set) var script: Script
        /// The redeem script, when the output is pay-to-script-hash (`PSBT_OUT_REDEEM_SCRIPT`).
        public var redeemScript: Script?
        /// The witness script, when the output is pay-to-witness-script-hash (`PSBT_OUT_WITNESS_SCRIPT`).
        public var witnessScript: Script?
        /// The BIP32 origins of the public keys in the output's script, by key (`PSBT_OUT_BIP32_DERIVATION`).
        public var derivationPaths: [PublicKey: DerivationPath]
        /// The internal key of a taproot output, as an x-only key (`PSBT_OUT_TAP_INTERNAL_KEY`).
        public var tapInternalKey: PublicKey?
        /// A taproot output's script tree (`PSBT_OUT_TAP_TREE`).
        public var tapTree: TapscriptTree?
        /// The BIP32 origins of a taproot output's x-only keys, by key (`PSBT_OUT_TAP_BIP32_DERIVATION`).
        public var tapDerivationPaths: [PublicKey: TapKeySource]
        /// Proprietary fields, by key: identifier, subtype and key data (`PSBT_OUT_PROPRIETARY`).
        public var proprietaryFields: [ProprietaryKey: [UInt8]]

        var additionalTypes: KeyedValues

        func map(_ version: Version) -> PSBTMap {
            var entries: KeyedValues = [:]
            if version == .v2 {
                entries[.init(PartiallySignedTransaction.Output.KeyType.amount)] = (0..<8).map {
                    UInt8(truncatingIfNeeded: value.rawValue >> (8 * $0))
                }
                entries[.init(PartiallySignedTransaction.Output.KeyType.script)] = script.data
            }
            if let redeemScript {
                entries[.init(PartiallySignedTransaction.Output.KeyType.redeemScript)] = redeemScript.data
            }
            if let witnessScript {
                entries[.init(PartiallySignedTransaction.Output.KeyType.witnessScript)] = witnessScript.data
            }
            for (k, p) in derivationPaths {
                entries[.init(PartiallySignedTransaction.Output.KeyType.derivationPath, data: k.data)] = p.data
            }
            if let tapInternalKey {
                entries[.init(PartiallySignedTransaction.Output.KeyType.tapInternalKey)] = [UInt8](
                    tapInternalKey.xOnlyData)
            }
            if let tapTree {
                entries[.init(PartiallySignedTransaction.Output.KeyType.tapTree)] = PartiallySignedTransaction.encode(
                    tapTree)
            }
            for (k, source) in tapDerivationPaths {
                entries[
                    .init(PartiallySignedTransaction.Output.KeyType.tapDerivationPath, data: [UInt8](k.xOnlyData))] =
                    PartiallySignedTransaction.encode(source)
            }
            var proprietaryTypes = KeyedValues()
            for (key, v) in proprietaryFields {
                let keyData = ProprietarySuperKey(key).data
                proprietaryTypes[.init(PartiallySignedTransaction.Output.KeyType.proprietary, data: keyData)] = v
            }
            entries.merge(proprietaryTypes) { lhs, _ in lhs }
            entries.merge(additionalTypes) { lhs, _ in lhs }
            return .init(entries: entries)
        }

        mutating func combine(with other: PartiallySignedTransaction.Output) {
            if redeemScript == nil, let newValue = other.redeemScript {
                redeemScript = newValue
            }
            if witnessScript == nil, let newValue = other.witnessScript {
                witnessScript = newValue
            }
            derivationPaths.merge(other.derivationPaths) { (current, _) in current }
            if tapInternalKey == nil { tapInternalKey = other.tapInternalKey }
            if tapTree == nil { tapTree = other.tapTree }
            tapDerivationPaths.merge(other.tapDerivationPaths) { (current, _) in current }
            proprietaryFields.merge(other.proprietaryFields) { (current, _) in current }
            additionalTypes.merge(other.additionalTypes) { (current, _) in current }
        }
    }

    /// Creates a version 0 PSBT of an unsigned transaction, as BIP174's creator does.
    ///
    /// The PSBT has an empty map for each of the transaction's inputs and outputs, for updaters to fill in. Its
    /// inputs and outputs are the transaction's, and can't change.
    ///
    /// - Parameter tx: The transaction to sign, without script signatures or witnesses.
    /// - Throws: ``PartiallySignedTransactionError/unsignedTransactionHasScriptSig`` or ``PartiallySignedTransactionError/unsignedTransactionHasWitness`` when an input of the transaction is
    ///   signed.
    public init(_ tx: Transaction) throws(PartiallySignedTransactionError) {
        guard tx.ins.allSatisfy({ $0.script == .empty }) else { throw .unsignedTransactionHasScriptSig }
        guard tx.ins.allSatisfy({ $0.witness.stack.isEmpty }) else { throw .unsignedTransactionHasWitness }
        try self.init(
            version: .v0, transactionVersion: tx.version, fallbackLocktime: tx.locktime, modifiable: nil,
            extendedPublicKeys: [:], proprietaryFields: [:],
            ins: tx.ins.map { Input(outpoint: $0.outpoint, sequence: $0.sequence) },
            outs: tx.outs.map { Output(value: $0.value, script: $0.script) }, additionalTypes: [:])
    }

    /// Creates a version 2 PSBT, as BIP370's creator does.
    ///
    /// By default the PSBT has no inputs or outputs. Let constructors add them with `modifiable`, or give them
    /// here:
    ///
    /// ```swift
    /// var psbt = try PartiallySignedTransaction(modifiable: [.inputs, .outputs])
    /// try psbt.appendInput(.init(outpoint: outpoint, witnessPreviousOutput: previousOutput))
    /// ```
    ///
    /// - Parameters:
    ///   - transactionVersion: The transaction's version, which must be at least 2 when `modifiable` lets
    ///     constructors add or remove inputs or outputs.
    ///   - fallbackLocktime: The transaction's lock time when no input requires one; `0` when `nil`.
    ///   - modifiable: What constructors may change; nothing when `nil`.
    ///   - ins: The inputs' maps.
    ///   - outs: The outputs' maps.
    /// - Throws: ``PartiallySignedTransactionError/transactionVersionTooLow``; ``PartiallySignedTransactionError/invalidRequiredLocktime`` when an input's required lock
    ///   time is out of its range; ``PartiallySignedTransactionError/indeterminateLocktime`` when the inputs require lock times of different
    ///   kinds.
    public init(
        transactionVersion: Transaction.Version = .v2, fallbackLocktime: Transaction.Locktime? = nil,
        modifiable: Modifiable? = nil, ins: [Input] = [], outs: [Output] = []
    ) throws(PartiallySignedTransactionError) {
        if let modifiable, !modifiable.isDisjoint(with: [.inputs, .outputs]) {
            guard transactionVersion >= .v2 else { throw .transactionVersionTooLow }
        }
        for input in ins { try Self.checkRequiredLocktimes(input) }
        _ = try Self.locktime(ins, fallback: fallbackLocktime)
        try self.init(
            version: .v2, transactionVersion: transactionVersion, fallbackLocktime: fallbackLocktime,
            modifiable: modifiable,
            extendedPublicKeys: [:], proprietaryFields: [:], ins: ins, outs: outs,
            additionalTypes: [:])
    }

    private init(
        version: Version, transactionVersion: Transaction.Version, fallbackLocktime: Transaction.Locktime?,
        modifiable: Modifiable?, extendedPublicKeys: [ExtendedKey: DerivationPath],
        proprietaryFields: [ProprietaryKey: [UInt8]],
        ins: [Input], outs: [Output], additionalTypes: KeyedValues
    ) throws(PartiallySignedTransactionError) {
        for input in ins {
            if let previousTransaction = input.previousTransaction {
                guard input.outpoint.txID == previousTransaction.id else { throw .transactionIDMismatch }
            }
        }
        self.version = version
        self.transactionVersion = transactionVersion
        self.fallbackLocktime = fallbackLocktime
        self.modifiable = modifiable
        self.extendedPublicKeys = extendedPublicKeys
        self.proprietaryFields = proprietaryFields
        self.ins = ins
        self.outs = outs
        self.additionalTypes = additionalTypes
    }

    /// Parses a PSBT from its serialization.
    ///
    /// ```swift
    /// let psbt = try PartiallySignedTransaction(bytes)
    /// ```
    ///
    /// - Parameter bytes: The PSBT's serialization, all of it.
    /// - Throws: An error that says what makes the bytes an invalid PSBT, as ``PartiallySignedTransactionError/invalidValue(_:)`` with the field
    ///   whose value isn't valid.
    public init(_ bytes: some Collection<UInt8>) throws(PartiallySignedTransactionError) {
        self = try Self.parse(Array(bytes))
    }

    /// Parses a PSBT from all of `bytes`; called by name, since in the package `init(_:)` with an array resolves to
    /// the untyped one of `BinaryDecodable`.
    private static func parse(_ bytes: [UInt8]) throws(PartiallySignedTransactionError) -> Self {
        var input = ParserSpan(bytes.span.bytes)
        return try Self(parsing: &input, format: nil)
    }

    /// Parses a PSBT from its base64 encoding, the text form BIP174 defines.
    ///
    /// ```swift
    /// let psbt = try PartiallySignedTransaction(base64: text)
    /// ```
    ///
    /// - Parameter base64: The PSBT's bytes in base64.
    /// - Throws: ``PartiallySignedTransactionError/invalidBase64`` when the text isn't base64; otherwise an error that says what makes the
    ///   bytes an invalid PSBT, as ``init(_:)-(Collection<UInt8>)`` does.
    public init(base64: String) throws(PartiallySignedTransactionError) {
        guard let data = Base64.decode(base64) else { throw .invalidBase64 }
        self = try Self.parse(data)
    }

    /// The PSBT's serialization in base64, the text form BIP174 defines.
    ///
    /// Use it to show a PSBT, or to pass it to software that reads PSBTs as text. ``serialized`` is its
    /// serialization as bytes.
    public var base64: String { Base64.encode(data) }

    /// The PSBT's serialization (BIP174), which ``init(_:)-(Collection<UInt8>)`` parses.
    ///
    /// ``base64`` is the same bytes as text.
    public var serialized: [UInt8] { data }

    /// Parses a PSBT from the start of `input`, which it must take whole.
    ///
    /// Prefer ``init(_:)-(Collection<UInt8>)``, which parses a PSBT from its bytes.
    package init(parsing input: inout ParserSpan, format: Never?) throws(PartiallySignedTransactionError) {
        let magic: [UInt8]
        do {
            magic = try [UInt8](parsing: &input, byteCount: Self.magic.count)
        } catch {
            throw .invalidPrefix // Not enought bytes to decode the prefix
        }
        guard magic == Self.magic else {
            throw .invalidPrefix
        }

        // Global types
        let globalMap: PSBTMap
        do throws(PSBTMapError) {
            globalMap = try .init(parsing: &input, format: nil)
        } catch .duplicateKey {
            throw .duplicateKey
        } catch {
            throw .invalidGlobalMap
        }

        var tx = Transaction?.none
        var version = Version?.none
        var transactionVersion = Transaction.Version?.none
        var fallbackLocktime = Transaction.Locktime?.none
        var inputCount = Int?.none
        var outputCount = Int?.none
        var modifiable = Modifiable?.none
        var extendedPublicKeys = [ExtendedKey: DerivationPath]()
        var proprietaryFields: [ProprietaryKey: [UInt8]] = [:]
        var additionalTypes: KeyedValues = [:]
        for (k, v) in globalMap.entries {
            switch k.type {
            case PartiallySignedTransaction.KeyType.unsignedTransaction.rawValue:
                guard k.data.isEmpty else {
                    throw .invalidKey(.global(.unsignedTransaction))
                }
                guard let unsignedTransaction = Self.decode(Transaction.self, v, format: .noWitness) else {
                    throw .invalidValue(.global(.unsignedTransaction))
                }
                tx = unsignedTransaction
            case PartiallySignedTransaction.KeyType.extendedPublicKey.rawValue:
                guard let xpub = Self.decode(ExtendedKey.self, k.data), !xpub.isPrivate else {
                    throw .invalidKey(.global(.extendedPublicKey))
                }
                guard v.count == (xpub.depth + 1) * MemoryLayout<UInt32>.size, let path = try? DerivationPath(v) else {
                    throw .invalidValue(.global(.extendedPublicKey))
                }
                extendedPublicKeys[xpub] = path
            case PartiallySignedTransaction.KeyType.transactionVersion.rawValue:
                guard k.data.isEmpty else { throw .invalidKey(.global(.transactionVersion)) }
                guard let value = Self.decode(Transaction.Version.self, v) else {
                    throw .invalidValue(.global(.transactionVersion))
                }
                transactionVersion = value
            case PartiallySignedTransaction.KeyType.fallbackLocktime.rawValue:
                guard k.data.isEmpty else { throw .invalidKey(.global(.fallbackLocktime)) }
                guard let value = Self.decode(Transaction.Locktime.self, v) else {
                    throw .invalidValue(.global(.fallbackLocktime))
                }
                fallbackLocktime = value
            case PartiallySignedTransaction.KeyType.inputCount.rawValue:
                guard k.data.isEmpty else { throw .invalidKey(.global(.inputCount)) }
                guard let count = Self.count(v) else { throw .invalidValue(.global(.inputCount)) }
                inputCount = count
            case PartiallySignedTransaction.KeyType.outputCount.rawValue:
                guard k.data.isEmpty else { throw .invalidKey(.global(.outputCount)) }
                guard let count = Self.count(v) else { throw .invalidValue(.global(.outputCount)) }
                outputCount = count
            case PartiallySignedTransaction.KeyType.modifiable.rawValue:
                guard k.data.isEmpty else { throw .invalidKey(.global(.modifiable)) }
                guard v.count == 1 else { throw .invalidValue(.global(.modifiable)) }
                modifiable = Modifiable(rawValue: v[0])
            case PartiallySignedTransaction.KeyType.version.rawValue:
                guard k.data.isEmpty else {
                    throw .invalidKey(.global(.version))
                }
                guard v.count == 4 else { throw .invalidValue(.global(.version)) }
                // Four bytes that aren't a version this implementation knows.
                guard let knownVersion = try? Version(v) else { throw .unsupportedVersion }
                version = knownVersion
            case PartiallySignedTransaction.KeyType.proprietary.rawValue:
                guard let key = try? ProprietarySuperKey(k.data) else { throw .invalidKey(.global(.proprietary)) }
                proprietaryFields[ProprietaryKey(key)] = v
            default:
                additionalTypes[k] = v
            }
        }

        var ins: [Input] = []
        var outs: [Output] = []
        switch version ?? .v0 {
        case .v0:
            guard let tx else { throw .missingUnsignedTransaction }
            guard
                transactionVersion == nil, fallbackLocktime == nil, inputCount == nil, outputCount == nil,
                modifiable == nil
            else { throw .excludedField }
            guard tx.ins.allSatisfy({ $0.script == .empty }) else { throw .unsignedTransactionHasScriptSig }
            guard tx.ins.allSatisfy({ $0.witness.stack.isEmpty }) else { throw .unsignedTransactionHasWitness }
            for txIn in tx.ins { ins.append(try Input(parsing: &input, spending: txIn)) }
            for txOut in tx.outs { outs.append(try Output(parsing: &input, creating: txOut)) }
            transactionVersion = tx.version
            fallbackLocktime = tx.locktime
        case .v2:
            guard tx == nil else { throw .excludedField }
            guard transactionVersion != nil else { throw .missingTransactionVersion }
            guard let inputCount else { throw .missingInputCount }
            guard let outputCount else { throw .missingOutputCount }
            // Each map takes at least a byte, so the counts can't be more than what's left.
            for _ in 0..<inputCount { ins.append(try Input(parsing: &input, spending: nil)) }
            for _ in 0..<outputCount { outs.append(try Output(parsing: &input, creating: nil)) }
        }
        // A PSBT ends with its last output map.
        guard input.isEmpty else { throw .extraDataAfterOutputMaps }
        guard let transactionVersion else { throw .missingTransactionVersion }
        try self.init(
            version: version ?? .v0, transactionVersion: transactionVersion, fallbackLocktime: fallbackLocktime,
            modifiable: modifiable,
            extendedPublicKeys: extendedPublicKeys, proprietaryFields: proprietaryFields, ins: ins, outs: outs,
            additionalTypes: additionalTypes)
    }

    /// The PSBT's version, 0 or 2 (`PSBT_GLOBAL_VERSION`).
    ///
    /// Change it with ``convert(to:)``.
    public internal(set) var version: Version
    /// The version of the transaction.
    ///
    /// In a version 0 PSBT it's the unsigned transaction's; in a version 2 PSBT, its `PSBT_GLOBAL_TX_VERSION` field.
    public internal(set) var transactionVersion: Transaction.Version
    /// The transaction's lock time when no input requires one, or `nil` for `0`.
    ///
    /// In a version 0 PSBT it's the unsigned transaction's lock time; in a version 2 PSBT, its
    /// `PSBT_GLOBAL_FALLBACK_LOCKTIME` field. The transaction's lock time is ``locktime``.
    public internal(set) var fallbackLocktime: Transaction.Locktime?
    /// What constructors may change in a version 2 PSBT, or `nil` for nothing (`PSBT_GLOBAL_TX_MODIFIABLE`).
    ///
    /// Signers clear flags as they sign, so that the transaction they signed stays the same; constructors done
    /// with inputs or outputs clear them with ``disallowModifying(_:)``. Version 0 PSBTs have no flags.
    public internal(set) var modifiable: Modifiable?
    /// The BIP32 origins of extended public keys the transaction's keys derive from, by key (`PSBT_GLOBAL_XPUB`).
    public var extendedPublicKeys: [ExtendedKey: DerivationPath]
    /// Proprietary fields, by key: identifier, subtype and key data (`PSBT_GLOBAL_PROPRIETARY`).
    public var proprietaryFields: [ProprietaryKey: [UInt8]]
    /// The inputs' maps, in the transaction's order of inputs.
    ///
    /// Change an input's map through ``subscript(input:)``.
    public internal(set) var ins: [Input]
    /// The outputs' maps, in the transaction's order of outputs.
    ///
    /// Change an output's map through ``subscript(output:)``.
    public internal(set) var outs: [Output]

    var additionalTypes: KeyedValues

    /// The transaction the PSBT is for, without signatures.
    ///
    /// A version 0 PSBT's unsigned transaction is its `PSBT_GLOBAL_UNSIGNED_TX` field. A version 2 PSBT's is the
    /// transaction its inputs' and outputs' fields make, with the lock time ``locktime`` determines.
    ///
    /// - Throws: ``PartiallySignedTransactionError/indeterminateLocktime`` when the inputs require lock times of different kinds.
    public var unsignedTransaction: Transaction {
        get throws(PartiallySignedTransactionError) {
            transaction(locktime: try locktime)
        }
    }

    /// An identifier of the PSBT that stays the same as updaters change its inputs' sequences.
    ///
    /// It's the ID of the unsigned transaction with every sequence number `0`, as BIP370 defines. Two PSBTs with
    /// the same unique ID are of the same transaction, and can be combined.
    ///
    /// - Throws: ``PartiallySignedTransactionError/indeterminateLocktime`` when the inputs require lock times of different kinds.
    public var uniqueID: TransactionIdentifier {
        get throws(PartiallySignedTransactionError) {
            var tx = try unsignedTransaction
            for i in tx.ins.indices { tx.ins[i].sequence = .initial }
            return tx.id
        }
    }

    /// The transaction with the PSBT's inputs and outputs and lock time `locktime`.
    private func transaction(locktime: Transaction.Locktime) -> Transaction {
        Transaction(
            version: transactionVersion, locktime: locktime,
            ins: ins.map { .init(outpoint: $0.outpoint, sequence: $0.sequence ?? .final) },
            outs: outs.map { .init(value: $0.value, script: $0.script) })
    }

    /// Counts the bytes of the PSBT's serialization.
    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(Self.magic)
        counter.count(globalMap)
        for input in ins {
            counter.count(input.map(version))
        }
        for out in outs {
            counter.count(out.map(version))
        }
    }

    /// Writes the PSBT's serialization to `out`.
    ///
    /// Prefer ``serialized`` or ``base64``. A PSBT always serializes the same: each map's fields in order of key type
    /// and key data.
    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(contentsOf: Self.magic)
        try globalMap.encode(into: &out)
        for input in ins {
            try input.map(version).encode(into: &out)
        }
        for output in outs {
            try output.map(version).encode(into: &out)
        }
    }

    /// Accesses the map of the input at index `i`, whose fields updaters, signers and finalizers fill in.
    ///
    /// ```swift
    /// psbt[input: 0].witnessPreviousOutput = previousOutput
    /// psbt[input: 0].witnessScript = witnessScript
    /// ```
    ///
    /// The input's ``Input/outpoint``, ``Input/sequence`` and required lock times are the transaction's, and
    /// setting a map with different ones is a programmer error. Set a version 2 input's sequence with
    /// ``setSequence(_:ofInput:)``, and add and remove inputs with ``appendInput(_:)`` and ``removeInput(at:)``.
    ///
    /// - Precondition: `i` is a valid index of ``ins``.
    public subscript(input i: Int) -> Input {
        get { ins[i] }
        set {
            precondition(
                newValue.outpoint == ins[i].outpoint && newValue.sequence == ins[i].sequence
                    && newValue.requiredTimeLocktime == ins[i].requiredTimeLocktime
                    && newValue.requiredHeightLocktime == ins[i].requiredHeightLocktime,
                "An input's outpoint, sequence and required lock times are the transaction's.")
            ins[i] = newValue
        }
    }

    /// Accesses the map of the output at index `i`, whose fields updaters fill in.
    ///
    /// ```swift
    /// psbt[output: 1].derivationPaths[changeKey] = changePath
    /// ```
    ///
    /// The output's ``Output/value`` and ``Output/script`` are the transaction's, and setting a map with different
    /// ones is a programmer error. Add and remove outputs with ``appendOutput(_:)`` and ``removeOutput(at:)``.
    ///
    /// - Precondition: `i` is a valid index of ``outs``.
    public subscript(output i: Int) -> Output {
        get { outs[i] }
        set {
            precondition(
                newValue.value == outs[i].value && newValue.script == outs[i].script,
                "An output's amount and script are the transaction's.")
            outs[i] = newValue
        }
    }

    /// Sets the sequence number of an input of a version 2 PSBT, as BIP370 lets updaters do.
    ///
    /// The PSBT's ``uniqueID`` doesn't change.
    ///
    /// - Parameters:
    ///   - sequence: The input's new sequence number.
    ///   - i: The index of the input.
    /// - Throws: ``PartiallySignedTransactionError/requiresVersion2`` for a version 0 PSBT, whose sequences are its unsigned transaction's.
    public mutating func setSequence(_ sequence: Transaction.Input.Sequence, ofInput i: Int)
        throws(PartiallySignedTransactionError)
    {
        guard version == .v2 else { throw .requiresVersion2 }
        ins[i].sequence = sequence
    }

    /// Checks that every input can be signed, as ``checkForSigning(input:)`` checks one.
    ///
    /// - Throws: The error of the first input that can't be signed.
    public func checkForSigning() throws(PartiallySignedTransactionError) {
        for i in ins.indices { try checkForSigning(input: i) }
    }

    /// Checks what BIP174's signer must before it signs an input.
    ///
    /// The input's previous transaction must be the one it spends from, its redeem and witness scripts those the
    /// output it spends commits to, and its witness previous output a segwit output.
    /// ``sign(input:using:allowing:)`` checks this itself.
    ///
    /// - Parameter i: The index of the input.
    /// - Throws: ``PartiallySignedTransactionError/missingPreviousOutput``, ``PartiallySignedTransactionError/transactionIDMismatch``,
    ///   ``PartiallySignedTransactionError/previousTransactionMissingOutput``, ``PartiallySignedTransactionError/witnessPreviousOutputMismatch``, ``PartiallySignedTransactionError/missingRedeemScript``,
    ///   ``PartiallySignedTransactionError/wrongRedeemScript``, ``PartiallySignedTransactionError/missingWitnessScript``, ``PartiallySignedTransactionError/wrongWitnessScript``,
    ///   ``PartiallySignedTransactionError/missingWitnessPreviousOutput`` or ``PartiallySignedTransactionError/nonSegwitPreviousOutput``, for what's wrong with the input.
    public func checkForSigning(input i: Int) throws(PartiallySignedTransactionError) {
        let psbtIn = ins[i]
        let outpoint = psbtIn.outpoint
        if let previousTransaction = psbtIn.previousTransaction {
            guard previousTransaction.id == outpoint.txID else { throw .transactionIDMismatch }
            guard UInt64(outpoint.rawValue32) < UInt64(previousTransaction.outs.count) else {
                throw .previousTransactionMissingOutput
            }
        }
        if let witnessPreviousOutput = psbtIn.witnessPreviousOutput {
            let isPayToWitnessScriptHash: Bool
            let witnessProgram: Script
            // Signer checks
            if witnessPreviousOutput.script.isPayToScriptHash {
                guard let redeemScript = psbtIn.redeemScript else {
                    throw .missingRedeemScript
                }
                guard redeemScript.isSegwit else {
                    throw .nonSegwitPreviousOutput
                }
                witnessProgram = redeemScript
                isPayToWitnessScriptHash = redeemScript.isPayToWitnessScriptHash
                // Check the redeem script is not the correct one for P2SH
                guard case .pushBytes(let hash) = witnessPreviousOutput.script.ops[1] else {
                    preconditionFailure()
                }
                guard Hash160.hash(data: redeemScript.data).elementsEqual(hash) else {
                    throw .wrongRedeemScript
                }
            } else {
                guard witnessPreviousOutput.script.isSegwit else {
                    throw .nonSegwitPreviousOutput
                }
                witnessProgram = witnessPreviousOutput.script
                isPayToWitnessScriptHash = witnessPreviousOutput.script.isPayToWitnessScriptHash
            }
            if isPayToWitnessScriptHash {
                guard let witnessScript = psbtIn.witnessScript else {
                    throw .missingWitnessScript
                }
                guard case .pushBytes(let hashWitness) = witnessProgram.ops[1] else {
                    preconditionFailure()
                }
                guard SHA256.hash(data: witnessScript.data).elementsEqual(hashWitness) else {
                    throw .wrongWitnessScript
                }
            }
            // If there's a prevout transaction, the outpoint must match the witness previous output
            if let previousTransaction = psbtIn.previousTransaction {
                let prevout = previousTransaction.outs[Int(outpoint.rawValue32)]
                guard prevout == witnessPreviousOutput else {
                    throw .witnessPreviousOutputMismatch
                }
            }
        } else {
            // A witness previous output was _not_ provided.
            guard let previousTransaction = psbtIn.previousTransaction else {
                throw .missingPreviousOutput
            }
            let prevout = previousTransaction.outs[Int(outpoint.rawValue32)]
            guard !prevout.script.isSegwit else {
                throw .missingWitnessPreviousOutput
            }
            if prevout.script.isPayToScriptHash {
                guard let redeemScript = psbtIn.redeemScript else {
                    throw .missingRedeemScript
                }
                guard !redeemScript.isSegwit else {
                    throw .missingWitnessPreviousOutput
                }
                // Check the redeem script is not the correct one for P2SH
                guard case .pushBytes(let hash) = prevout.script.ops[1] else {
                    preconditionFailure()
                }
                guard Hash160.hash(data: redeemScript.data).elementsEqual(hash) else {
                    throw .wrongRedeemScript
                }
            }
        }
    }

    /// Signs an input with a key, as BIP174's signer does, and adds the signature to the input.
    ///
    /// The signer signs wherever the input's script has the key:
    ///
    /// - A legacy or segwit version 0 input, when its script, redeem script or witness script has the public key
    ///   or its hash. The signature goes to ``Input/partialSignatures``.
    /// - A taproot input by its key path, when the key is ``Input/tapInternalKey``, and by every leaf of
    ///   ``Input/tapLeafScripts`` whose script has its x-only key. Signing a taproot input takes the output each
    ///   input of the transaction spends.
    ///
    /// When the key isn't in the input's script, nothing is added. The signature has the input's
    /// ``Input/sighashType``, or `SIGHASH_ALL` for ECDSA and `SIGHASH_DEFAULT` for Schnorr signatures without one.
    /// The sighash type decides what others may change after the signature, as the outputs with `SIGHASH_NONE`,
    /// so the signer signs only with those it allows:
    ///
    /// ```swift
    /// try psbt.sign(input: 0, using: secretKey)  // SIGHASH_ALL only
    /// try psbt.sign(input: 1, using: secretKey, allowing: [.all, .singleAnyCanPay])
    /// ```
    ///
    /// In a version 2 PSBT, a signature also clears the ``modifiable`` flags it doesn't allow, as BIP370 says:
    /// inputs stay modifiable only for `SIGHASH_ANYONECANPAY`, and outputs only for `SIGHASH_NONE`. A
    /// `SIGHASH_SINGLE` signature sets ``Modifiable/hasSighashSingle``.
    ///
    /// - Parameters:
    ///   - i: The index of the input to sign.
    ///   - secretKey: The key to sign with.
    ///   - allowedSighashTypes: The sighash types the signer may sign with; `SIGHASH_DEFAULT` counts as
    ///     `SIGHASH_ALL`.
    /// - Throws: ``PartiallySignedTransactionError/sighashTypeNotAllowed`` when the input's sighash type isn't one of `allowedSighashTypes`;
    ///   ``PartiallySignedTransactionError/unsupportedSighashType`` when it isn't one the input's kind of signature can have;
    ///   ``PartiallySignedTransactionError/indeterminateLocktime`` when the inputs require lock times of different kinds; or an error of
    ///   ``checkForSigning(input:)`` for an input that can't be signed.
    public mutating func sign(
        input i: Int, using secretKey: SecretKey, allowing allowedSighashTypes: [SighashType] = [.all]
    ) throws(PartiallySignedTransactionError) {
        try checkForSigning(input: i)
        let unsigned = ins[i]
        let isTaproot = try prevout(i).script.witnessVersionProgram?.0 == 1
        let sighashType = isTaproot ? try taprootSighashType(input: i) : try ecdsaSighashType(input: i)
        // SIGHASH_DEFAULT (`nil`) signs as SIGHASH_ALL does.
        guard allowedSighashTypes.contains(sighashType ?? .all) else { throw .sighashTypeNotAllowed }
        if isTaproot {
            try signTaproot(input: i, using: secretKey)
        } else {
            try signECDSA(input: i, using: secretKey)
        }
        if version == .v2, ins[i] != unsigned, var flags = modifiable {
            // SIGHASH_DEFAULT (`nil`) signs as SIGHASH_ALL does.
            if !(sighashType?.isAnyCanPay ?? false) { flags.remove(.inputs) }
            if !(sighashType?.isNone ?? false) { flags.remove(.outputs) }
            if sighashType?.isSingle ?? false { flags.insert(.hasSighashSingle) }
            modifiable = flags
        }
    }

    /// What the combiner does with a field that both PSBTs have, with different values.
    public enum ConflictResolution: Sendable {
        /// Keeps the value of the PSBT being combined into, as BIP174 lets combiners do.
        case keepCurrent
        /// Throws ``PartiallySignedTransactionError/combiningConflictingValues(_:)``, and combines nothing.
        case reject
    }

    /// Merges another PSBT of the same transaction into this one, as BIP174's combiner does.
    ///
    /// Combine the PSBTs that signers signed separately to collect their signatures in one:
    ///
    /// ```swift
    /// var psbt = signedByAlice
    /// try psbt.combine(with: signedByBob)
    /// ```
    ///
    /// Two version 0 PSBTs combine when they have the same unsigned transaction, and two version 2 PSBTs when
    /// they have the same ``uniqueID``. The combined version 2 PSBT's ``modifiable`` flags let constructors do what
    /// both PSBTs let them, so its flags never conflict.
    ///
    /// - Parameters:
    ///   - other: The PSBT to merge in.
    ///   - resolution: What to do with a field that both PSBTs have, with different values, as two signatures for
    ///     one key.
    /// - Throws: ``PartiallySignedTransactionError/combiningDifferentTransactions`` when `other` is of another transaction or version;
    ///   ``PartiallySignedTransactionError/combiningConflictingValues(_:)`` when the PSBTs conflict and `resolution` is
    ///   ``ConflictResolution/reject``; ``PartiallySignedTransactionError/indeterminateLocktime`` when a version 2 PSBT's lock time can't be
    ///   determined.
    public mutating func combine(
        with other: PartiallySignedTransaction, onConflict resolution: ConflictResolution = .keepCurrent
    ) throws(PartiallySignedTransactionError) {
        guard version == other.version else { throw .combiningDifferentTransactions }
        switch version {
        case .v0:
            guard try unsignedTransaction == other.unsignedTransaction else { throw .combiningDifferentTransactions }
        case .v2: guard try uniqueID == other.uniqueID else { throw .combiningDifferentTransactions }
        }
        if resolution == .reject {
            try Self.checkConflicts(globalMap, other.globalMap, ignoring: KeyType.modifiable.rawValue) {
                KeyType(rawValue: $0).map(Field.global)
            }
            for i in ins.indices {
                try Self.checkConflicts(ins[i].map(version), other.ins[i].map(version)) {
                    Input.KeyType(rawValue: $0).map(Field.input)
                }
            }
            for i in outs.indices {
                try Self.checkConflicts(outs[i].map(version), other.outs[i].map(version)) {
                    Output.KeyType(rawValue: $0).map(Field.output)
                }
            }
        }
        var combined = self
        if combined.fallbackLocktime == nil { combined.fallbackLocktime = other.fallbackLocktime }
        if modifiable != nil || other.modifiable != nil {
            let (flags, otherFlags) = (modifiable ?? [], other.modifiable ?? [])
            // Inputs or outputs stay modifiable if both allow it, and any signature with SIGHASH_SINGLE counts.
            let both = flags.intersection(otherFlags).intersection([.inputs, .outputs])
            let sighashSingle = otherFlags.intersection(.hasSighashSingle)
            combined.modifiable = flags.subtracting([.inputs, .outputs]).union(sighashSingle).union(both)
        }
        combined.extendedPublicKeys.merge(other.extendedPublicKeys) { (current, _) in current }
        combined.proprietaryFields.merge(other.proprietaryFields) { (current, _) in current }
        combined.additionalTypes.merge(other.additionalTypes) { (current, _) in current }
        for i in ins.indices {
            combined.ins[i].combine(with: other.ins[i])
        }
        for i in outs.indices {
            combined.outs[i].combine(with: other.outs[i])
        }
        // Required lock times one of them lacks mustn't make the transaction another.
        guard try combined.uniqueID == uniqueID else { throw .combiningDifferentTransactions }
        self = combined
    }

    /// Returns this PSBT with another PSBT of the same transaction merged in.
    ///
    /// See ``combine(with:onConflict:)``.
    ///
    /// - Parameters:
    ///   - other: The PSBT to merge in.
    ///   - resolution: What to do with a field that both PSBTs have, with different values.
    /// - Returns: The combined PSBT.
    public func combined(
        with other: PartiallySignedTransaction, onConflict resolution: ConflictResolution = .keepCurrent
    ) throws(PartiallySignedTransactionError) -> PartiallySignedTransaction {
        var combined = self
        try combined.combine(with: other, onConflict: resolution)
        return combined
    }

    /// Throws `combiningConflictingValues` with the field of type `field(type)` when `map` and `other` have a key
    /// with different values, unless of type `ignoredType`.
    private static func checkConflicts(
        _ map: PSBTMap, _ other: PSBTMap, ignoring ignoredType: Int? = nil, field: (Int) -> Field?
    ) throws(PartiallySignedTransactionError) {
        for (key, value) in map.entries where key.type != ignoredType {
            if let otherValue = other.entries[key], otherValue != value {
                throw .combiningConflictingValues(field(key.type))
            }
        }
    }

    /// Returns the signed transaction, ready to broadcast, as BIP174's transaction extractor does.
    ///
    /// Finalize every input first with ``finalize(allowMalleable:)``.
    ///
    /// - Returns: The unsigned transaction with each input's final script signature and witness.
    /// - Throws: ``PartiallySignedTransactionError/unfinalizedInput(_:)`` with the index of the first input that isn't finalized;
    ///   ``PartiallySignedTransactionError/indeterminateLocktime`` when a version 2 PSBT's inputs require lock times of different kinds.
    public func extractTransaction() throws(PartiallySignedTransactionError) -> Transaction {
        if let i = ins.firstIndex(where: { !$0.isFinalized }) {
            throw .unfinalizedInput(i)
        }
        var tx = try unsignedTransaction
        for i in ins.indices {
            let psbtIn = ins[i]
            if let scriptSig = psbtIn.finalScriptSig {
                tx.ins[i].script = scriptSig
            }
            if let witness = psbtIn.finalScriptWitness {
                tx.ins[i].witness = witness
            }
        }
        return tx
    }

    private var globalMap: PSBTMap {
        var entries: KeyedValues = [:]
        switch version {
        case .v0:
            // v0 inputs don't require lock times: the lock time is the transaction's.
            entries[.init(PartiallySignedTransaction.KeyType.unsignedTransaction)] =
                transaction(locktime: fallbackLocktime ?? .disabled).data
        case .v2:
            entries[.init(PartiallySignedTransaction.KeyType.transactionVersion)] = transactionVersion.data
            if let fallbackLocktime {
                entries[.init(PartiallySignedTransaction.KeyType.fallbackLocktime)] = fallbackLocktime.data
            }
            entries[.init(PartiallySignedTransaction.KeyType.inputCount)] = VarInt(ins.count).data
            entries[.init(PartiallySignedTransaction.KeyType.outputCount)] = VarInt(outs.count).data
            if let modifiable { entries[.init(PartiallySignedTransaction.KeyType.modifiable)] = [modifiable.rawValue] }
            entries[.init(PartiallySignedTransaction.KeyType.version)] = version.data
        }
        for (xpub, path) in extendedPublicKeys {
            entries[.init(PartiallySignedTransaction.KeyType.extendedPublicKey, data: xpub.data)] = path.data
        }
        var proprietaryTypes = KeyedValues()
        for (key, v) in proprietaryFields {
            let keyData = ProprietarySuperKey(key).data
            proprietaryTypes[.init(PartiallySignedTransaction.KeyType.proprietary, data: keyData)] = v
        }
        entries.merge(proprietaryTypes) { lhs, _ in lhs }
        entries.merge(additionalTypes) { lhs, _ in lhs }
        return .init(entries: entries)
    }

    private static let magic: [UInt8] = [0x70, 0x73, 0x62, 0x74, 0xff]

    /// The value of type `T` that `bytes` are, all of them, or `nil`.
    ///
    /// BIP174 makes a PSBT invalid when a value doesn't match the format of its type, as when bytes are left over.
    static func decode<T: BinaryDecodable>(_: T.Type, _ bytes: [UInt8], format: T.BinaryFormat? = nil) -> T? {
        var input = ParserSpan(bytes.span.bytes)
        guard let value = try? T(parsing: &input, format: format), input.isEmpty else { return nil }
        return value
    }

    /// The count that `bytes` are a minimally encoded compact size of, or `nil`.
    private static func count(_ bytes: [UInt8]) -> Int? {
        guard let count = decode(VarInt.self, bytes)?.value, VarInt(count).data == bytes else { return nil }
        return count
    }
}

/// The key data of a proprietary field: a length-prefixed identifier, then a subtype as a compact size and the rest
/// of the key data.
private struct ProprietarySuperKey: Hashable, BinaryCodable {
    init(_ key: PartiallySignedTransaction.ProprietaryKey) {
        id = key.identifier
        subkey = .init(type: key.subtype, data: key.keyData)
    }

    init(parsing input: inout ParserSpan, format: Never?) throws(PSBTMapError) {
        let length = try PSBTMap.length(parsing: &input, else: .invalidValueEncoding)
        do {
            id = try [UInt8](parsing: &input, byteCount: length)
        } catch {
            throw .invalidValueEncoding
        }
        subkey = try Self.subkey(parsing: &input)
    }

    /// The subtype and key data that follow the identifier: what's left of the key, not a length-prefixed key.
    private static func subkey(parsing input: inout ParserSpan) throws(PSBTMapError) -> PSBTMap.Key {
        guard let type = (try? VarInt(parsing: &input))?.value,
            let data = try? [UInt8](parsing: &input, byteCount: input.count)
        else { throw .invalidKeyEncoding }
        return .init(type: type, data: data)
    }

    let id: [UInt8]
    let subkey: PSBTMap.Key

    func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(id, variable: true)
        counter.count(VarInt(subkey.type))
        counter.count(subkey.data)
    }

    func encode(into out: inout OutputRawSpan, format: Never?) throws {
        try VarInt(id.count).encode(into: &out)
        out.append(contentsOf: id)
        try VarInt(subkey.type).encode(into: &out)
        out.append(contentsOf: subkey.data)
    }
}

extension PartiallySignedTransaction.ProprietaryKey {
    fileprivate init(_ key: ProprietarySuperKey) {
        self.init(identifier: key.id, subtype: key.subkey.type, keyData: key.subkey.data)
    }
}
