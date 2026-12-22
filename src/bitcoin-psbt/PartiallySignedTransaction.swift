import Crypto

public import struct BinaryParsing.ParserSpan
public import typealias BitcoinBase.Amount
public import struct BitcoinBase.Outpoint
public import struct BitcoinBase.Script
public import struct BitcoinBase.ScriptBool // Internal
public import struct BitcoinBase.SighashType
public import struct BitcoinBase.Transaction
public import struct BitcoinBase.TransactionIdentifier
public import struct BitcoinBase.TransactionOutput
public import typealias BitcoinCrypto.BinaryCodable
public import protocol BitcoinCrypto.BinaryDecodable // Internal
public import struct BitcoinCrypto.BinarySizeCounter
public import struct BitcoinCrypto.ECDSASignature
public import typealias BitcoinCrypto.Hash160 // Internal
public import struct BitcoinCrypto.PublicKey
public import typealias BitcoinCrypto.RIPEMD160 // Internal
public import typealias BitcoinCrypto.SHA256 // Internal
public import struct BitcoinCrypto.SHA256d // Internal
public import struct BitcoinCrypto.SecretKey
public import struct BitcoinCrypto.VarInt // Internal
public import struct BitcoinWallet.DerivationPath
public import struct BitcoinWallet.ExtendedKey

typealias KeyedValues = [PSBTMap.Key: [UInt8]]

/// A Partially Signed Bitcoin Transaction (PSBT).
///
/// The Partially Signed Bitcoin Transaction (PSBT) format consists of key-value maps. Each map consists of a sequence of key-value records, terminated by a `0x00` byte.
///
///     <psbt> := <magic> <global-map> <input-map>* <output-map>*
///     <magic> := 0x70 0x73 0x62 0x74 0xFF
///     <global-map> := <keypair>* 0x00
///     <input-map> := <keypair>* 0x00
///     <output-map> := <keypair>* 0x00
///     <keypair> := <key> <value>
///     <key> := <keylen> <keytype> <keydata>
///     <value> := <valuelen> <valuedata>
///
/// Where:
///
/// `<keytype>` - A compact size unsigned integer representing the type. This compact size unsigned integer must be minimally encoded, i.e. if the value can be represented using one byte, it must be represented as one byte. There can be multiple entries with the same `<keytype>` within a specific `<map>`, but the `<key>` must be unique.
/// `<keylen>` - The compact size unsigned integer containing the combined length of `<keytype>` and `<keydata>`
/// `<valuelen>` - The compact size unsigned integer containing the length of `<valuedata>`.
/// `<magic>` - Magic bytes which are ASCII for psbt [2] followed by a separator of `0xff`. This integer must be serialized in most significant byte order.
///
public struct PartiallySignedTransaction: Equatable, Sendable, BinaryCodable {
    public struct Input: Equatable, Sendable {
        public init(
            outpoint: Outpoint,
            sequence: Transaction.Input.Sequence? = nil,
            requiredTimeLocktime: Transaction.Locktime? = nil,
            requiredHeightLocktime: Transaction.Locktime? = nil,
            previousTransaction: Transaction? = nil,
            witnessPrevout: TransactionOutput? = nil,
            partialSignatures: [PublicKey: ECDSASignature.Extended] = [:],
            sighashType: Int? = nil,
            redeemScript: Script? = nil,
            witnessScript: Script? = nil,
            derivationPaths: [PublicKey: DerivationPath] = [:],
            finalScriptSig: Script? = nil,
            finalScriptWitness: Transaction.Witness? = nil,
            ripemd160Preimages: Set<[UInt8]> = [],
            sha256Preimages: Set<[UInt8]> = [],
            hash160Preimages: Set<[UInt8]> = [],
            hash256Preimages: Set<[UInt8]> = [],
            tapKeySignature: [UInt8]? = nil,
            tapScriptSignatures: [TapScriptSignatureKey: [UInt8]] = [:],
            tapLeafScripts: [[UInt8]: TapLeafScript] = [:],
            tapDerivationPaths: [PublicKey: TapKeySource] = [:],
            tapInternalKey: PublicKey? = nil,
            tapMerkleRoot: [UInt8]? = nil,
            proprietaryInfo: ProprietaryInfo = [:]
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
            self.witnessPrevout = witnessPrevout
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
            self.proprietaryInfo = proprietaryInfo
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
                throw .missingInputMaps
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
            var witnessPrevout = TransactionOutput?.none

            var partialSignatures = [PublicKey: ECDSASignature.Extended]()
            var sighashType = Int?.none

            var redeemScript = Script?.none
            var witnessScript = Script?.none

            var derivationPaths = [PublicKey: DerivationPath]()

            var finalScriptSig = Script?.none
            var finalScriptWitness = Transaction.Witness?.none

            var ripemd160Preimages = Set<[UInt8]>()
            var sha256Preimages = Set<[UInt8]>()
            var hash160Preimages = Set<[UInt8]>()
            var hash256Preimages = Set<[UInt8]>()

            var tapKeySignature = [UInt8]?.none
            var tapScriptSignatures = [TapScriptSignatureKey: [UInt8]]()
            var tapLeafScripts = [[UInt8]: TapLeafScript]()
            var tapDerivationPaths = [PublicKey: TapKeySource]()
            var tapInternalKey = PublicKey?.none
            var tapMerkleRoot = [UInt8]?.none

            var proprietaryInfo: ProprietaryInfo = [:]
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
                case PartiallySignedTransaction.Input.KeyType.witnessPrevout.rawValue:
                    guard k.data.isEmpty else {
                        throw .invalidKey(.input(.witnessPrevout))
                    }
                    guard let out = PartiallySignedTransaction.decode(TransactionOutput.self, v) else {
                        throw .invalidValue(.input(.witnessPrevout))
                    }
                    witnessPrevout = out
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
                    // On 32-bit platforms, values past `Int.max` don't fit.
                    guard let value = Int(exactly: v.reversed().reduce(0) { $0 << 8 | UInt32($1) }) else {
                        throw .invalidValue(.input(.sighashType))
                    }
                    sighashType = value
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
                    guard PartiallySignedTransaction.isTaprootSignature(v) else {
                        throw .invalidValue(.input(.tapKeySignature))
                    }
                    tapKeySignature = v
                case PartiallySignedTransaction.Input.KeyType.tapScriptSignature.rawValue:
                    guard k.data.count == 64, let key = PartiallySignedTransaction.xOnlyKey(Array(k.data.prefix(32)))
                    else {
                        throw .invalidKey(.input(.tapScriptSignature))
                    }
                    guard PartiallySignedTransaction.isTaprootSignature(v) else {
                        throw .invalidValue(.input(.tapScriptSignature))
                    }
                    tapScriptSignatures[.init(key: key, leafHash: Array(k.data.suffix(32)))] = v
                case PartiallySignedTransaction.Input.KeyType.tapLeafScript.rawValue:
                    // A control block: the leaf version and internal key, and up to 128 hashes.
                    guard k.data.count >= 33, k.data.count <= 33 + 32 * 128, (k.data.count - 33).isMultiple(of: 32)
                    else { throw .invalidKey(.input(.tapLeafScript)) }
                    // The script, then the leaf version, which the control block's first byte also has.
                    guard let version = v.last, version == k.data[0] & 0xfe,
                        let script = try? Script(Array(v.dropLast()))
                    else { throw .invalidValue(.input(.tapLeafScript)) }
                    tapLeafScripts[k.data] = .init(script: script, leafVersion: version)
                case PartiallySignedTransaction.Input.KeyType.tapDerivationPath.rawValue:
                    guard let key = PartiallySignedTransaction.xOnlyKey(k.data) else {
                        throw .invalidKey(.input(.tapDerivationPath))
                    }
                    guard let source = PartiallySignedTransaction.decodeTapKeySource(v) else {
                        throw .invalidValue(.input(.tapDerivationPath))
                    }
                    tapDerivationPaths[key] = source
                case PartiallySignedTransaction.Input.KeyType.tapInternalKey.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.input(.tapInternalKey)) }
                    guard let key = PartiallySignedTransaction.xOnlyKey(v) else {
                        throw .invalidValue(.input(.tapInternalKey))
                    }
                    tapInternalKey = key
                case PartiallySignedTransaction.Input.KeyType.tapMerkleRoot.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.input(.tapMerkleRoot)) }
                    guard v.count == 32 else { throw .invalidValue(.input(.tapMerkleRoot)) }
                    tapMerkleRoot = v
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
                    if proprietaryInfo[key.id] == nil { proprietaryInfo[key.id] = [:] }
                    proprietaryInfo[key.id]![.init(key.subkey)] = v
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
                guard let previousTxID else { throw .missingPreviousTxID }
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
            self.witnessPrevout = witnessPrevout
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
            self.proprietaryInfo = proprietaryInfo
            self.additionalTypes = additionalTypes
        }

        /// The output the input spends: `PSBT_IN_PREVIOUS_TXID` and `PSBT_IN_OUTPUT_INDEX` (BIP370), or the
        /// unsigned transaction's in a v0 PSBT.
        public internal(set) var outpoint: Outpoint
        /// The input's sequence number: `PSBT_IN_SEQUENCE` (BIP370), or the unsigned transaction's in a v0 PSBT.
        ///
        /// Without one, the input is final (`0xffffffff`).
        public internal(set) var sequence: Transaction.Input.Sequence?
        /// The earliest time the input may be spent at, as the transaction's lock time
        /// (`PSBT_IN_REQUIRED_TIME_LOCKTIME`, BIP370): at least 500000000.
        public internal(set) var requiredTimeLocktime: Transaction.Locktime?
        /// The earliest block height the input may be spent at, as the transaction's lock time
        /// (`PSBT_IN_REQUIRED_HEIGHT_LOCKTIME`, BIP370): more than 0 and less than 500000000.
        public internal(set) var requiredHeightLocktime: Transaction.Locktime?
        public var previousTransaction: Transaction?
        public var witnessPrevout: TransactionOutput?
        public var partialSignatures: [PublicKey: ECDSASignature.Extended]
        /// The sighash type signatures must use (`PSBT_IN_SIGHASH_TYPE`), as the 32-bit value of the field.
        ///
        /// Without one, signers use `SIGHASH_ALL` for ECDSA signatures and `SIGHASH_DEFAULT` for Schnorr ones. See
        /// ``setSighashType(_:)``.
        public var sighashType: Int?
        public var redeemScript: Script?
        public var witnessScript: Script?
        public var derivationPaths: [PublicKey: DerivationPath]
        public var finalScriptSig: Script?
        public var finalScriptWitness: Transaction.Witness?
        public var ripemd160Preimages: Set<[UInt8]>
        public var sha256Preimages: Set<[UInt8]>
        public var hash160Preimages: Set<[UInt8]>
        public var hash256Preimages: Set<[UInt8]>
        /// The key-path signature (`PSBT_IN_TAP_KEY_SIG`).
        public var tapKeySignature: [UInt8]?
        /// Signatures for leaves of the script tree (`PSBT_IN_TAP_SCRIPT_SIG`).
        public var tapScriptSignatures: [TapScriptSignatureKey: [UInt8]]
        /// The leaves that may be spent, by control block (`PSBT_IN_TAP_LEAF_SCRIPT`).
        public var tapLeafScripts: [[UInt8]: TapLeafScript]
        /// The origins of x-only keys (`PSBT_IN_TAP_BIP32_DERIVATION`).
        public var tapDerivationPaths: [PublicKey: TapKeySource]
        /// The x-only internal key (`PSBT_IN_TAP_INTERNAL_KEY`).
        public var tapInternalKey: PublicKey?
        /// The merkle root of the script tree (`PSBT_IN_TAP_MERKLE_ROOT`).
        public var tapMerkleRoot: [UInt8]?
        public var proprietaryInfo: ProprietaryInfo

        var additionalTypes: KeyedValues

        /// Sets ``sighashType`` to the value of `sighashType`, or to `0` (`SIGHASH_DEFAULT`) for `nil`.
        public mutating func setSighashType(_ sighashType: SighashType?) {
            self.sighashType = Int(sighashType?.value ?? 0)
        }

        /// Whether the input has a signature, partial or in its final script signature or witness.
        var isSigned: Bool {
            !partialSignatures.isEmpty || tapKeySignature != nil || !tapScriptSignatures.isEmpty
                || finalScriptSig != nil
                || finalScriptWitness != nil
        }

        static func isTimeLocktime(_ locktime: Transaction.Locktime) -> Bool {
            locktime.locktimeValue >= Transaction.Locktime.minClock.locktimeValue
        }

        static func isHeightLocktime(_ locktime: Transaction.Locktime) -> Bool {
            locktime.locktimeValue > 0 && locktime.locktimeValue < Transaction.Locktime.minClock.locktimeValue
        }

        mutating func combine(with other: PartiallySignedTransaction.Input) {
            if sequence == nil { sequence = other.sequence }
            if requiredTimeLocktime == nil { requiredTimeLocktime = other.requiredTimeLocktime }
            if requiredHeightLocktime == nil { requiredHeightLocktime = other.requiredHeightLocktime }
            if previousTransaction == nil, let newValue = other.previousTransaction {
                previousTransaction = newValue
            }
            if witnessPrevout == nil, let newValue = other.witnessPrevout {
                witnessPrevout = newValue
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
            proprietaryInfo.merge(other.proprietaryInfo) { (current, _) in current }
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
            if let witnessPrevout {
                entries[.init(PartiallySignedTransaction.Input.KeyType.witnessPrevout)] = witnessPrevout.data
            }
            for (k, s) in partialSignatures {
                entries[.init(PartiallySignedTransaction.Input.KeyType.partialSignature, data: k.data)] = s.data
            }
            if let sighashType {
                entries[.init(PartiallySignedTransaction.Input.KeyType.sighashType)] = (0..<4).map {
                    UInt8(truncatingIfNeeded: sighashType >> (8 * $0))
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
                entries[.init(PartiallySignedTransaction.Input.KeyType.tapKeySignature)] = tapKeySignature
            }
            for (k, sig) in tapScriptSignatures {
                entries[
                    .init(
                        PartiallySignedTransaction.Input.KeyType.tapScriptSignature,
                        data: [UInt8](k.key.xOnlyData) + k.leafHash)] = sig
            }
            for (controlBlock, leaf) in tapLeafScripts {
                entries[.init(PartiallySignedTransaction.Input.KeyType.tapLeafScript, data: controlBlock)] =
                    leaf.script.data + [leaf.leafVersion]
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
                entries[.init(PartiallySignedTransaction.Input.KeyType.tapMerkleRoot)] = tapMerkleRoot
            }
            var proprietaryTypes: KeyedValues = [:]
            for (id, subkey) in proprietaryInfo {
                for (k, v) in subkey {
                    let keyData = ProprietarySuperKey(id: id, subkey: .init(type: k.type, data: k.data)).data
                    proprietaryTypes[.init(PartiallySignedTransaction.Input.KeyType.proprietary, data: keyData)] = v
                }
            }
            entries.merge(proprietaryTypes) { lhs, _ in lhs }
            entries.merge(additionalTypes) { lhs, _ in lhs }
            return .init(entries: entries)
        }
    }

    public struct Output: Equatable, Sendable {
        public init(
            value: Amount,
            script: Script,
            redeemScript: Script? = nil,
            witnessScript: Script? = nil,
            derivationPaths: [PublicKey: DerivationPath] = [:],
            tapInternalKey: PublicKey? = nil,
            tapTree: [TapTreeLeaf]? = nil,
            tapDerivationPaths: [PublicKey: TapKeySource] = [:],
            proprietaryInfo: ProprietaryInfo = [:]
        ) {
            self.value = value
            self.script = script
            self.tapInternalKey = tapInternalKey
            self.tapTree = tapTree
            self.tapDerivationPaths = tapDerivationPaths
            self.redeemScript = redeemScript
            self.witnessScript = witnessScript
            self.derivationPaths = derivationPaths
            self.proprietaryInfo = proprietaryInfo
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
                throw .missingOutputMaps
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
            var tapTree = [TapTreeLeaf]?.none
            var tapDerivationPaths = [PublicKey: TapKeySource]()

            var proprietaryInfo: ProprietaryInfo = [:]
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
                    guard let key = PartiallySignedTransaction.xOnlyKey(v) else {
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
                    guard let key = PartiallySignedTransaction.xOnlyKey(k.data) else {
                        throw .invalidKey(.output(.tapDerivationPath))
                    }
                    guard let source = PartiallySignedTransaction.decodeTapKeySource(v) else {
                        throw .invalidValue(.output(.tapDerivationPath))
                    }
                    tapDerivationPaths[key] = source
                case PartiallySignedTransaction.Output.KeyType.amount.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.output(.amount)) }
                    guard v.count == 8 else { throw .invalidValue(.output(.amount)) }
                    value = Amount(Int64(bitPattern: v.reversed().reduce(0) { $0 << 8 | UInt64($1) }))
                case PartiallySignedTransaction.Output.KeyType.script.rawValue:
                    guard k.data.isEmpty else { throw .invalidKey(.output(.script)) }
                    guard let outputScript = try? Script(v) else { throw .invalidValue(.output(.script)) }
                    script = outputScript
                case PartiallySignedTransaction.Output.KeyType.proprietary.rawValue:
                    guard let key = try? ProprietarySuperKey(k.data) else { throw .invalidKey(.output(.proprietary)) }
                    if proprietaryInfo[key.id] == nil { proprietaryInfo[key.id] = [:] }
                    proprietaryInfo[key.id]![.init(key.subkey)] = v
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
            self.proprietaryInfo = proprietaryInfo
            self.additionalTypes = additionalTypes
        }

        /// The output's amount: `PSBT_OUT_AMOUNT` (BIP370), or the unsigned transaction's in a v0 PSBT.
        public internal(set) var value: Amount
        /// The output's script: `PSBT_OUT_SCRIPT` (BIP370), or the unsigned transaction's in a v0 PSBT.
        public internal(set) var script: Script
        public var redeemScript: Script?
        public var witnessScript: Script?
        public var derivationPaths: [PublicKey: DerivationPath]
        /// The x-only internal key (`PSBT_OUT_TAP_INTERNAL_KEY`).
        public var tapInternalKey: PublicKey?
        /// The script tree's leaves, in depth-first order (`PSBT_OUT_TAP_TREE`).
        public var tapTree: [TapTreeLeaf]?
        /// The origins of x-only keys (`PSBT_OUT_TAP_BIP32_DERIVATION`).
        public var tapDerivationPaths: [PublicKey: TapKeySource]
        public var proprietaryInfo: ProprietaryInfo

        var additionalTypes: KeyedValues

        func map(_ version: Version) -> PSBTMap {
            var entries: KeyedValues = [:]
            if version == .v2 {
                entries[.init(PartiallySignedTransaction.Output.KeyType.amount)] = (0..<8).map {
                    UInt8(truncatingIfNeeded: Int64(value) >> (8 * $0))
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
            for (id, subkey) in proprietaryInfo {
                for (k, v) in subkey {
                    let keyData = ProprietarySuperKey(id: id, subkey: .init(type: k.type, data: k.data)).data
                    proprietaryTypes[.init(PartiallySignedTransaction.Output.KeyType.proprietary, data: keyData)] = v
                }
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
            proprietaryInfo.merge(other.proprietaryInfo) { (current, _) in current }
            additionalTypes.merge(other.additionalTypes) { (current, _) in current }
        }
    }

    /// Creates a v0 PSBT of an unsigned transaction (BIP174's creator), with an empty input and output map for
    /// each of its inputs and outputs.
    ///
    /// - Throws: `unlockScriptNonEmpty` or `witnessNonEmpty` when the transaction is signed.
    public init(_ tx: Transaction) throws(PartiallySignedTransactionError) {
        guard tx.ins.allSatisfy({ $0.script == .empty }) else { throw .unlockScriptNonEmpty }
        guard tx.ins.allSatisfy({ $0.witness.stack.isEmpty }) else { throw .witnessNonEmpty }
        try self.init(
            version: .v0, transactionVersion: tx.version, fallbackLocktime: tx.locktime, modifiable: nil,
            xpubDerivations: [:], proprietaryInfo: [:],
            ins: tx.ins.map { Input(outpoint: $0.outpoint, sequence: $0.sequence) },
            outs: tx.outs.map { Output(value: $0.value, script: $0.script) }, additionalTypes: [:])
    }

    /// Creates a v2 PSBT (BIP370's creator), by default without inputs or outputs for constructors to add.
    ///
    /// - Parameters:
    ///   - transactionVersion: The transaction's version, at least 2 when `modifiable` lets inputs or outputs be added.
    ///   - fallbackLocktime: The transaction's lock time when no input requires one; `0` when `nil`.
    ///   - modifiable: Whether constructors may add or remove inputs and outputs; neither when `nil`.
    /// - Throws: `transactionVersionTooLow`; `invalidRequiredLocktime` or `indeterminateLocktime` when the inputs'
    ///   required lock times are out of their ranges or of kinds no lock time satisfies.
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
            xpubDerivations: [:], proprietaryInfo: [:], ins: ins, outs: outs,
            additionalTypes: [:])
    }

    private init(
        version: Version, transactionVersion: Transaction.Version, fallbackLocktime: Transaction.Locktime?,
        modifiable: Modifiable?, xpubDerivations: [ExtendedKey: DerivationPath], proprietaryInfo: ProprietaryInfo,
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
        self.xpubDerivations = xpubDerivations
        self.proprietaryInfo = proprietaryInfo
        self.ins = ins
        self.outs = outs
        self.additionalTypes = additionalTypes
    }

    public init(parsing input: inout ParserSpan, format: Never?) throws(PartiallySignedTransactionError) {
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
            throw .invalidOrMissingGlobalMap
        }

        var tx = Transaction?.none
        var version = Version?.none
        var transactionVersion = Transaction.Version?.none
        var fallbackLocktime = Transaction.Locktime?.none
        var inputCount = Int?.none
        var outputCount = Int?.none
        var modifiable = Modifiable?.none
        var xpubDerivations = [ExtendedKey: DerivationPath]()
        var proprietaryInfo: ProprietaryInfo = [:]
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
                guard let xpub = Self.decode(ExtendedKey.self, k.data), !xpub.hasSecretKey else {
                    throw .invalidKey(.global(.extendedPublicKey))
                }
                guard v.count == (xpub.depth + 1) * MemoryLayout<UInt32>.size, let path = try? DerivationPath(v) else {
                    throw .invalidValue(.global(.extendedPublicKey))
                }
                xpubDerivations[xpub] = path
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
                if proprietaryInfo[key.id] == nil { proprietaryInfo[key.id] = [:] }
                proprietaryInfo[key.id]![.init(key.subkey)] = v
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
            guard tx.ins.allSatisfy({ $0.script == .empty }) else { throw .unlockScriptNonEmpty }
            guard tx.ins.allSatisfy({ $0.witness.stack.isEmpty }) else { throw .witnessNonEmpty }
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
            xpubDerivations: xpubDerivations, proprietaryInfo: proprietaryInfo, ins: ins, outs: outs,
            additionalTypes: additionalTypes)
    }

    /// The PSBT's version (`PSBT_GLOBAL_VERSION`).
    public internal(set) var version: Version
    /// The transaction's version: `PSBT_GLOBAL_TX_VERSION` (BIP370), or the unsigned transaction's in a v0 PSBT.
    public internal(set) var transactionVersion: Transaction.Version
    /// The transaction's lock time when no input requires one: `PSBT_GLOBAL_FALLBACK_LOCKTIME` (BIP370), or the
    /// unsigned transaction's lock time in a v0 PSBT. `0` when `nil`.
    public internal(set) var fallbackLocktime: Transaction.Locktime?
    /// What constructors may change (`PSBT_GLOBAL_TX_MODIFIABLE`, BIP370); nothing when `nil`.
    public internal(set) var modifiable: Modifiable?
    public var xpubDerivations: [ExtendedKey: DerivationPath]
    public var proprietaryInfo: ProprietaryInfo
    public internal(set) var ins: [Input]
    public internal(set) var outs: [Output]

    var additionalTypes: KeyedValues

    /// The unsigned transaction: the v0 PSBT's, or the one BIP370 constructs from a v2 PSBT's fields, with the lock
    /// time of ``locktime``.
    ///
    /// - Throws: `indeterminateLocktime`, when the inputs require lock times of different kinds.
    public var unsignedTransaction: Transaction {
        get throws(PartiallySignedTransactionError) {
            transaction(locktime: try locktime)
        }
    }

    /// The txid of the unsigned transaction with every sequence number `0`, which identifies the PSBT even as
    /// updaters and combiners change its sequences (BIP370).
    ///
    /// - Throws: `indeterminateLocktime`, when the inputs require lock times of different kinds.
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

    public func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(Self.magic)
        counter.count(globalMap)
        for input in ins {
            counter.count(input.map(version))
        }
        for out in outs {
            counter.count(out.map(version))
        }
    }

    public func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(contentsOf: Self.magic)
        try globalMap.encode(into: &out)
        for input in ins {
            try input.map(version).encode(into: &out)
        }
        for output in outs {
            try output.map(version).encode(into: &out)
        }
    }

    /// Input `i`'s map, whose fields updaters, signers and finalizers fill in.
    ///
    /// The input's outpoint, sequence and required lock times are the transaction's: setting an input with others
    /// is a programmer error. Set v2 sequences with ``setSequence(_:ofInput:)``, and add and remove inputs with
    /// ``appendInput(_:)`` and ``removeInput(at:)``.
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

    /// Output `i`'s map, whose fields updaters fill in.
    ///
    /// The output's amount and script are the transaction's: setting an output with others is a programmer error.
    /// Add and remove outputs with ``appendOutput(_:)`` and ``removeOutput(at:)``.
    public subscript(output i: Int) -> Output {
        get { outs[i] }
        set {
            precondition(
                newValue.value == outs[i].value && newValue.script == outs[i].script,
                "An output's amount and script are the transaction's.")
            outs[i] = newValue
        }
    }

    /// Sets input `i`'s sequence number (`PSBT_IN_SEQUENCE`), as BIP370 lets updaters of v2 PSBTs do.
    ///
    /// - Throws: `requiresVersion2` for a v0 PSBT, whose sequences are its unsigned transaction's.
    public mutating func setSequence(_ sequence: Transaction.Input.Sequence, ofInput i: Int)
        throws(PartiallySignedTransactionError)
    {
        guard version == .v2 else { throw .requiresVersion2 }
        ins[i].sequence = sequence
    }

    /// Checks every input as ``checkForSigning(input:)`` does.
    public func checkForSigning() throws(PartiallySignedTransactionError) {
        for i in ins.indices { try checkForSigning(input: i) }
    }

    /// Checks what BIP174's signer must before signing input `i`: that its previous transaction is the one the
    /// input spends, that its scripts are those of the output it spends, and that a witness previous output is
    /// a segwit one.
    public func checkForSigning(input i: Int) throws(PartiallySignedTransactionError) {
        let psbtIn = ins[i]
        let outpoint = psbtIn.outpoint
        if let previousTransaction = psbtIn.previousTransaction {
            guard previousTransaction.id == outpoint.txID else { throw .transactionIDMismatch }
            guard outpoint.out < previousTransaction.outs.count else { throw .previousTransactionMissingOutput }
        }
        if let witnessPrevout = psbtIn.witnessPrevout {
            let isPayToWitnessScriptHash: Bool
            let witnessProgram: Script
            // Signer checks
            if witnessPrevout.script.isPayToScriptHash {
                guard let redeemScript = psbtIn.redeemScript else {
                    throw .missingInputRedeemScript
                }
                guard redeemScript.isSegwit else {
                    throw .nonSegwitPreviousOutput
                }
                witnessProgram = redeemScript
                isPayToWitnessScriptHash = redeemScript.isPayToWitnessScriptHash
                // Check the redeem script is not the correct one for P2SH
                guard case .pushBytes(let hash) = witnessPrevout.script.ops[1] else {
                    preconditionFailure()
                }
                guard Hash160.hash(data: redeemScript.data).elementsEqual(hash) else {
                    throw .wrongRedeemScript
                }
            } else {
                guard witnessPrevout.script.isSegwit else {
                    throw .nonSegwitPreviousOutput
                }
                witnessProgram = witnessPrevout.script
                isPayToWitnessScriptHash = witnessPrevout.script.isPayToWitnessScriptHash
            }
            if isPayToWitnessScriptHash {
                guard let witnessScript = psbtIn.witnessScript else {
                    throw .missingWitnessRedeemScript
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
                let prevout = previousTransaction.outs[outpoint.out]
                guard prevout == witnessPrevout else {
                    throw .witnessPrevoutMismatch
                }
            }
        } else {
            // A witness previous output was _not_ provided.
            guard let previousTransaction = psbtIn.previousTransaction else {
                throw .missingPreviousOutput
            }
            let prevout = previousTransaction.outs[outpoint.out]
            guard !prevout.script.isSegwit else {
                throw .missingWitnessPreviousOutput
            }
            if prevout.script.isPayToScriptHash {
                guard let redeemScript = psbtIn.redeemScript else {
                    throw .missingInputRedeemScript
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

    /// Signs input `i` with `secretKey` (BIP174's signer), adding the signature to the input.
    ///
    /// Taproot inputs are signed as BIP371 says: by the key path when `secretKey` is the internal key, and in every
    /// leaf whose script has its x-only key. They need every input's previous output. Witness scripts of any kind
    /// are signed when they have the key or its hash. Without a sighash type, ECDSA signatures use `SIGHASH_ALL`
    /// and Schnorr signatures `SIGHASH_DEFAULT`.
    ///
    /// In a v2 PSBT, a new signature also updates ``modifiable`` as BIP370 says: inputs stop being modifiable
    /// unless it's `SIGHASH_ANYONECANPAY`, outputs unless it's `SIGHASH_NONE`, and a `SIGHASH_SINGLE` one sets
    /// ``Modifiable/hasSighashSingle``.
    ///
    /// The signer signs only with the sighash types it's told to allow: a PSBT's sighash type decides what others
    /// may change after the signature, as with `SIGHASH_NONE` the outputs, so it's the signer's to accept.
    ///
    /// - Parameters:
    ///   - i: The input to sign.
    ///   - secretKey: The key to sign with.
    ///   - allowedSighashTypes: The sighash types to sign with, of which a taproot input's `SIGHASH_DEFAULT` is
    ///     `SIGHASH_ALL`.
    /// - Throws: `sighashTypeNotAllowed` when the input's sighash type isn't in `allowedSighashTypes`;
    ///   `unsupportedSighashType` when it isn't one of the input's kind of signature; `indeterminateLocktime` when
    ///   the inputs require lock times of different kinds.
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

    /// What the combiner does with a field both PSBTs have, with different values.
    public enum ConflictResolution: Sendable {
        /// Keeps the value of the PSBT that `other` is combined into, as BIP174 lets combiners pick either.
        case keepCurrent
        /// Throws `combiningConflictingValues`, combining nothing.
        case reject
    }

    /// Merges `other`'s fields into this PSBT (BIP174's combiner).
    ///
    /// Two v0 PSBTs combine when they have the same unsigned transaction, and two v2 ones when they have the same
    /// ``uniqueID``. What v2 constructors may change is what both let them: a signature in either clears the flags
    /// it should (see ``sign(input:using:allowing:)``), so those flags never conflict.
    ///
    /// - Parameters:
    ///   - other: The PSBT to merge in.
    ///   - resolution: What to do with a field both PSBTs have, with different values, as two signatures of one
    ///     key or two sequences of one input.
    /// - Throws: `combiningDifferentTransactions` when `other` is for another transaction or of another version;
    ///   `combiningConflictingValues` when the PSBTs conflict and `resolution` is ``ConflictResolution/reject``;
    ///   `indeterminateLocktime` when a v2 PSBT's lock time can't be determined.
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
        combined.xpubDerivations.merge(other.xpubDerivations) { (current, _) in current }
        combined.proprietaryInfo.merge(other.proprietaryInfo) { (current, _) in current }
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

    /// This PSBT with `other`'s fields merged in; see ``combine(with:onConflict:)``.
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

    /// The network transaction, with every input's final script signature and witness (BIP174's extractor).
    ///
    /// - Throws: `unfinalizedInput(i)` when input `i` has neither (see ``finalize(allowMalleable:)``);
    ///   `indeterminateLocktime` when a v2 PSBT's inputs require lock times of different kinds.
    public func extractTransaction() throws(PartiallySignedTransactionError) -> Transaction {
        if let i = ins.firstIndex(where: { $0.finalScriptSig == nil && $0.finalScriptWitness == nil }) {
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
        for (xpub, path) in xpubDerivations {
            entries[.init(PartiallySignedTransaction.KeyType.extendedPublicKey, data: xpub.data)] = path.data
        }
        var proprietaryTypes = KeyedValues()
        for (id, subkey) in proprietaryInfo {
            for (k, v) in subkey {
                let keyData = ProprietarySuperKey(id: id, subkey: .init(type: k.type, data: k.data)).data
                proprietaryTypes[.init(PartiallySignedTransaction.KeyType.proprietary, data: keyData)] = v
            }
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
        guard let count = decode(VarInt.self, bytes), count.rawValue <= UInt64(Int.max),
            VarInt(Int(count.rawValue)).data == bytes
        else { return nil }
        return Int(count.rawValue)
    }
}

private struct ProprietarySuperKey: Hashable, BinaryCodable {
    init(id: [UInt8], subkey: PSBTMap.Key) {
        self.id = id
        self.subkey = subkey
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
        let countBeforeType = input.count
        guard let type = try? VarInt(parsing: &input), type.rawValue <= UInt64(Int.max),
            countBeforeType - input.count == VarInt(type.value).binarySize,
            let data = try? [UInt8](parsing: &input, byteCount: input.count)
        else { throw .invalidKeyEncoding }
        return .init(type: type.value, data: data)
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
