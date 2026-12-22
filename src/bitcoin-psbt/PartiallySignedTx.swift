import Crypto

public import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.Script
public import struct BitcoinBase.ScriptBool // Internal
public import struct BitcoinBase.SighashType
public import struct BitcoinBase.Transaction
public import struct BitcoinBase.TransactionOutput
public import typealias BitcoinCrypto.BinaryCodable
import protocol BitcoinCrypto.BinaryDecodable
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

public enum PartiallySignedTxState: Equatable, Sendable {
    case created, complete
}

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
public struct PartiallySignedTx: Equatable, Sendable, BinaryCodable {
    public struct In: Equatable, Sendable, BinaryCodable {
        public init(
            prevoutTx: Transaction? = nil,
            witnessPrevout: TransactionOutput? = nil,
            partialSigs: [PublicKey: ECDSASignature.Extended] = [:],
            sighashType: UInt32? = nil,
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
            self.tapKeySignature = tapKeySignature
            self.tapScriptSignatures = tapScriptSignatures
            self.tapLeafScripts = tapLeafScripts
            self.tapDerivationPaths = tapDerivationPaths
            self.tapInternalKey = tapInternalKey
            self.tapMerkleRoot = tapMerkleRoot
            self.prevoutTx = prevoutTx
            self.witnessPrevout = witnessPrevout
            self.partialSigs = partialSigs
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

        public init(parsing input: inout ParserSpan, format: Never?) throws(PartiallySignedTxError) {
            let map: PSBTMap
            do {
                map = try .init(parsing: &input)
            } catch PSBTMapError.duplicateKey {
                throw .duplicateKey
            } catch {
                throw .missingInputMaps
            }
            try self.init(from: map)
        }

        init(from map: PSBTMap) throws(PartiallySignedTxError) {
            var prevoutTx = Transaction?.none
            var witnessPrevout = TransactionOutput?.none

            var partialSigs = [PublicKey: ECDSASignature.Extended]()
            var sighashType = UInt32?.none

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
                case PSBTInputKeyType.nonWitnessUTXO.rawValue:
                    guard k.data.isEmpty else {
                        throw .nonEmptyInputKeyData("Non-witness UTXO")
                    }
                    guard let tx = PartiallySignedTx.decode(Transaction.self, v) else {
                        throw .invalidInputPreviousTransaction
                    }
                    prevoutTx = tx
                case PSBTInputKeyType.witnessUTXO.rawValue:
                    guard k.data.isEmpty else {
                        throw .nonEmptyInputKeyData("Witness UTXO")
                    }
                    guard let out = PartiallySignedTx.decode(TransactionOutput.self, v) else {
                        throw .invalidInputPreviousOutput
                    }
                    witnessPrevout = out
                case PSBTInputKeyType.partialSig.rawValue:
                    guard let pubkey = PublicKey(k.data) else {
                        throw .invalidPublicKey
                    }
                    guard let sig = ECDSASignature.Extended(v) else {
                        throw .invalidSignature
                    }
                    partialSigs[pubkey] = sig
                case PSBTInputKeyType.sighashType.rawValue:
                    guard k.data.isEmpty else {
                        throw .nonEmptyInputKeyData("Sighath type")
                    }
                    // Any 32-bit value: whether a signer can use it is the signer's to decide.
                    guard v.count == 4 else { throw .invalidInputSighashType }
                    sighashType = v.reversed().reduce(0) { $0 << 8 | UInt32($1) }
                case PSBTInputKeyType.redeemScript.rawValue:
                    guard k.data.isEmpty else {
                        throw .nonEmptyInputKeyData("Redeem script")
                    }
                    guard let script = try? Script(v) else {
                        throw .invalidInputRedeemScript
                    }
                    redeemScript = script
                case PSBTInputKeyType.witnessScript.rawValue:
                    guard k.data.isEmpty else {
                        throw .nonEmptyInputKeyData("Witness script")
                    }
                    guard let script = try? Script(v) else {
                        throw .invalidInputWitnessScript
                    }
                    witnessScript = script
                case PSBTInputKeyType.derivationPath.rawValue:
                    guard let pubkey = PublicKey(k.data) else {
                        throw .invalidPublicKey
                    }
                    guard let path = try? DerivationPath(v) else {
                        throw .invalidPublicKeyDerivation
                    }
                    derivationPaths[pubkey] = path
                case PSBTInputKeyType.finalScriptSig.rawValue:
                    guard k.data.isEmpty else {
                        throw .nonEmptyInputKeyData("Final scriptSig")
                    }
                    guard let script = try? Script(v) else {
                        throw .invalidInputFinalScriptSig
                    }
                    finalScriptSig = script
                case PSBTInputKeyType.finalScriptWitness.rawValue:
                    guard k.data.isEmpty else {
                        throw .nonEmptyInputKeyData("Final script witness")
                    }
                    guard let script = PartiallySignedTx.decode(Transaction.Witness.self, v) else {
                        throw .invalidInputFinalScriptWitness
                    }
                    finalScriptWitness = script
                case PSBTInputKeyType.ripemd160Preimage.rawValue:
                    let hash = k.data
                    let preimage = v
                    guard RIPEMD160.hash(data: preimage).elementsEqual(hash) else {
                        throw .hashPreimageMismatch
                    }
                    ripemd160Preimages.insert(preimage)
                case PSBTInputKeyType.sha256Preimage.rawValue:
                    let hash = k.data
                    let preimage = v
                    guard SHA256.hash(data: preimage).elementsEqual(hash) else {
                        throw .hashPreimageMismatch
                    }
                    sha256Preimages.insert(preimage)
                case PSBTInputKeyType.hash160Preimage.rawValue:
                    let hash = k.data
                    let preimage = v
                    guard Hash160.hash(data: preimage).elementsEqual(hash) else {
                        throw .hashPreimageMismatch
                    }
                    hash160Preimages.insert(preimage)
                case PSBTInputKeyType.hash256Preimage.rawValue:
                    let hash = k.data
                    let preimage = v
                    guard SHA256d.hash(data: preimage).elementsEqual(hash) else {
                        throw .hashPreimageMismatch
                    }
                    hash256Preimages.insert(preimage)
                case PSBTInputKeyType.tapKeySignature.rawValue:
                    guard k.data.isEmpty else { throw .nonEmptyInputKeyData("Taproot key signature") }
                    guard PartiallySignedTx.isTaprootSignature(v) else { throw .invalidSignature }
                    tapKeySignature = v
                case PSBTInputKeyType.tapScriptSignature.rawValue:
                    guard k.data.count == 64, let key = PartiallySignedTx.xOnlyKey(Array(k.data.prefix(32))) else {
                        throw .invalidPublicKey
                    }
                    guard PartiallySignedTx.isTaprootSignature(v) else { throw .invalidSignature }
                    tapScriptSignatures[.init(key: key, leafHash: Array(k.data.suffix(32)))] = v
                case PSBTInputKeyType.tapLeafScript.rawValue:
                    // A control block: the leaf version and internal key, and up to 128 hashes.
                    guard k.data.count >= 33, k.data.count <= 33 + 32 * 128, (k.data.count - 33).isMultiple(of: 32),
                        let version = v.last,
                        version == k.data[0] & 0xfe, let script = try? Script(Array(v.dropLast()))
                    else { throw .invalidInputWitnessScript }
                    tapLeafScripts[k.data] = .init(script: script, leafVersion: version)
                case PSBTInputKeyType.tapDerivationPath.rawValue:
                    guard let key = PartiallySignedTx.xOnlyKey(k.data) else { throw .invalidPublicKey }
                    guard let source = PartiallySignedTx.decodeTapKeySource(v) else { throw .invalidPublicKeyDerivation }
                    tapDerivationPaths[key] = source
                case PSBTInputKeyType.tapInternalKey.rawValue:
                    guard k.data.isEmpty else { throw .nonEmptyInputKeyData("Taproot internal key") }
                    guard let key = PartiallySignedTx.xOnlyKey(v) else { throw .invalidPublicKey }
                    tapInternalKey = key
                case PSBTInputKeyType.tapMerkleRoot.rawValue:
                    guard k.data.isEmpty else { throw .nonEmptyInputKeyData("Taproot merkle root") }
                    guard v.count == 32 else { throw .invalidInputKeyData }
                    tapMerkleRoot = v
                case PSBTInputKeyType.proprietary.rawValue:
                    guard let key = try? ProprietarySuperKey(k.data) else { throw .invalidProprietaryKey }
                    if proprietaryInfo[key.id] == nil { proprietaryInfo[key.id] = [:] }
                    proprietaryInfo[key.id]![.init(key.subkey)] = v
                default:
                    additionalTypes[k] = v
                }
            }

            self.prevoutTx = prevoutTx
            self.witnessPrevout = witnessPrevout
            self.partialSigs = partialSigs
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

        public internal(set) var prevoutTx: Transaction?
        public internal(set) var witnessPrevout: TransactionOutput?
        public internal(set) var partialSigs: [PublicKey: ECDSASignature.Extended]
        /// The sighash type signatures must use (`PSBT_IN_SIGHASH_TYPE`), as the 32-bit value of the field.
        ///
        /// Without one, signers use `SIGHASH_ALL` for ECDSA signatures and `SIGHASH_DEFAULT` for Schnorr ones.
        public internal(set) var sighashType: UInt32?
        public internal(set) var redeemScript: Script?
        public internal(set) var witnessScript: Script?
        public internal(set) var derivationPaths: [PublicKey: DerivationPath]
        public internal(set) var finalScriptSig: Script?
        public internal(set) var finalScriptWitness: Transaction.Witness?
        public internal(set) var ripemd160Preimages: Set<[UInt8]>
        public internal(set) var sha256Preimages: Set<[UInt8]>
        public internal(set) var hash160Preimages: Set<[UInt8]>
        public internal(set) var hash256Preimages: Set<[UInt8]>
        /// The key-path signature (`PSBT_IN_TAP_KEY_SIG`).
        public internal(set) var tapKeySignature: [UInt8]?
        /// Signatures for leaves of the script tree (`PSBT_IN_TAP_SCRIPT_SIG`).
        public internal(set) var tapScriptSignatures: [TapScriptSignatureKey: [UInt8]]
        /// The leaves that may be spent, by control block (`PSBT_IN_TAP_LEAF_SCRIPT`).
        public internal(set) var tapLeafScripts: [[UInt8]: TapLeafScript]
        /// The origins of x-only keys (`PSBT_IN_TAP_BIP32_DERIVATION`).
        public internal(set) var tapDerivationPaths: [PublicKey: TapKeySource]
        /// The x-only internal key (`PSBT_IN_TAP_INTERNAL_KEY`).
        public internal(set) var tapInternalKey: PublicKey?
        /// The merkle root of the script tree (`PSBT_IN_TAP_MERKLE_ROOT`).
        public internal(set) var tapMerkleRoot: [UInt8]?
        public internal(set) var proprietaryInfo: ProprietaryInfo

        private var additionalTypes: KeyedValues

        public func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
            counter.count(map)
        }

        public func encode(into out: inout OutputRawSpan, format: Never?) throws {
            try map.encode(into: &out)
        }

        mutating func combine(with other: PartiallySignedTx.In) {
            if prevoutTx == nil, let newValue = other.prevoutTx {
                prevoutTx = newValue
            }
            if witnessPrevout == nil, let newValue = other.witnessPrevout {
                witnessPrevout = newValue
            }
            partialSigs.merge(other.partialSigs) { (current, _) in current }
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

        var map: PSBTMap {
            var entries: KeyedValues = [:]
            if let prevoutTx {
                entries[.init(PSBTInputKeyType.nonWitnessUTXO)] = prevoutTx.data
            }
            if let witnessPrevout {
                entries[.init(PSBTInputKeyType.witnessUTXO)] = witnessPrevout.data
            }
            for (k, s) in partialSigs {
                entries[.init(PSBTInputKeyType.partialSig, data: k.data)] = s.data
            }
            if let sighashType {
                entries[.init(PSBTInputKeyType.sighashType)] = (0..<4).map {
                    UInt8(truncatingIfNeeded: sighashType >> (8 * $0))
                }
            }
            if let redeemScript {
                entries[.init(PSBTInputKeyType.redeemScript)] = redeemScript.data
            }
            if let witnessScript {
                entries[.init(PSBTInputKeyType.witnessScript)] = witnessScript.data
            }
            for (k, p) in derivationPaths {
                entries[.init(PSBTInputKeyType.derivationPath, data: k.data)] = p.data
            }
            if let finalScriptSig {
                entries[.init(PSBTInputKeyType.finalScriptSig)] = finalScriptSig.data
            }
            if let finalScriptWitness {
                entries[.init(PSBTInputKeyType.finalScriptWitness)] = finalScriptWitness.data
            }
            for preimage in ripemd160Preimages {
                entries[.init(PSBTInputKeyType.ripemd160Preimage, data: [UInt8](RIPEMD160.hash(data: preimage)))] =
                    preimage
            }
            for preimage in sha256Preimages {
                entries[.init(PSBTInputKeyType.sha256Preimage, data: [UInt8](SHA256.hash(data: preimage)))] = preimage
            }
            for preimage in hash160Preimages {
                entries[.init(PSBTInputKeyType.hash160Preimage, data: [UInt8](Hash160.hash(data: preimage)))] = preimage
            }
            for preimage in hash256Preimages {
                entries[.init(PSBTInputKeyType.hash256Preimage, data: [UInt8](SHA256d.hash(data: preimage)))] = preimage
            }
            if let tapKeySignature {
                entries[.init(PSBTInputKeyType.tapKeySignature)] = tapKeySignature
            }
            for (k, sig) in tapScriptSignatures {
                entries[.init(PSBTInputKeyType.tapScriptSignature, data: [UInt8](k.key.xOnlyData) + k.leafHash)] = sig
            }
            for (controlBlock, leaf) in tapLeafScripts {
                entries[.init(PSBTInputKeyType.tapLeafScript, data: controlBlock)] = leaf.script.data + [leaf.leafVersion]
            }
            for (k, source) in tapDerivationPaths {
                entries[.init(PSBTInputKeyType.tapDerivationPath, data: [UInt8](k.xOnlyData))] =
                    PartiallySignedTx.encode(source)
            }
            if let tapInternalKey {
                entries[.init(PSBTInputKeyType.tapInternalKey)] = [UInt8](tapInternalKey.xOnlyData)
            }
            if let tapMerkleRoot {
                entries[.init(PSBTInputKeyType.tapMerkleRoot)] = tapMerkleRoot
            }
            var proprietaryTypes: KeyedValues = [:]
            for (id, subkey) in proprietaryInfo {
                for (k, v) in subkey {
                    let keyData = ProprietarySuperKey(id: id, subkey: .init(type: k.type, data: k.data)).data
                    proprietaryTypes[.init(PSBTInputKeyType.proprietary, data: keyData)] = v
                }
            }
            entries.merge(proprietaryTypes) { lhs, _ in lhs }
            entries.merge(additionalTypes) { lhs, _ in lhs }
            return .init(entries: entries)
        }
    }

    public struct Out: Equatable, Sendable, BinaryCodable {
        public init(
            redeemScript: Script? = nil,
            witnessScript: Script? = nil,
            derivationPaths: [PublicKey: DerivationPath] = [:],
            tapInternalKey: PublicKey? = nil,
            tapTree: [TapTreeLeaf]? = nil,
            tapDerivationPaths: [PublicKey: TapKeySource] = [:],
            proprietaryInfo: ProprietaryInfo = [:]
        ) {
            self.tapInternalKey = tapInternalKey
            self.tapTree = tapTree
            self.tapDerivationPaths = tapDerivationPaths
            self.redeemScript = redeemScript
            self.witnessScript = witnessScript
            self.derivationPaths = derivationPaths
            self.proprietaryInfo = proprietaryInfo
            additionalTypes = [:]
        }

        public init(parsing input: inout ParserSpan, format: Never?) throws(PartiallySignedTxError) {
            let map: PSBTMap
            do {
                map = try .init(parsing: &input)
            } catch PSBTMapError.duplicateKey {
                throw .duplicateKey
            } catch {
                throw .missingOutputMaps
            }
            try self.init(from: map)
        }

        init(from map: PSBTMap) throws(PartiallySignedTxError) {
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
                case PSBTOutputKeyType.redeemScript.rawValue:
                    guard k.data.isEmpty else {
                        throw .nonEmptyOutputKeyData("Redeem script")
                    }
                    guard let script = try? Script(v) else {
                        throw .invalidOutputRedeemScript
                    }
                    redeemScript = script
                case PSBTOutputKeyType.witnessScript.rawValue:
                    guard k.data.isEmpty else {
                        throw .nonEmptyOutputKeyData("Witness script")
                    }
                    guard let script = try? Script(v) else {
                        throw .invalidOutputWitnessScript
                    }
                    witnessScript = script
                case PSBTOutputKeyType.derivationPath.rawValue:
                    guard let pubkey = PublicKey(k.data) else {
                        throw .invalidPublicKey
                    }
                    guard let path = try? DerivationPath(v) else {
                        throw .invalidPublicKeyDerivation
                    }
                    derivationPaths[pubkey] = path
                case PSBTOutputKeyType.tapInternalKey.rawValue:
                    guard k.data.isEmpty else { throw .nonEmptyOutputKeyData("Taproot internal key") }
                    guard let key = PartiallySignedTx.xOnlyKey(v) else { throw .invalidPublicKey }
                    tapInternalKey = key
                case PSBTOutputKeyType.tapTree.rawValue:
                    guard k.data.isEmpty else { throw .nonEmptyOutputKeyData("Taproot tree") }
                    guard let tree = PartiallySignedTx.decodeTapTree(v) else { throw .invalidOutputWitnessScript }
                    tapTree = tree
                case PSBTOutputKeyType.tapDerivationPath.rawValue:
                    guard let key = PartiallySignedTx.xOnlyKey(k.data) else { throw .invalidPublicKey }
                    guard let source = PartiallySignedTx.decodeTapKeySource(v) else { throw .invalidPublicKeyDerivation }
                    tapDerivationPaths[key] = source
                case PSBTOutputKeyType.proprietary.rawValue:
                    guard let key = try? ProprietarySuperKey(k.data) else { throw .invalidProprietaryKey }
                    if proprietaryInfo[key.id] == nil { proprietaryInfo[key.id] = [:] }
                    proprietaryInfo[key.id]![.init(key.subkey)] = v
                default:
                    additionalTypes[k] = v
                }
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

        public internal(set) var redeemScript: Script?
        public internal(set) var witnessScript: Script?
        public internal(set) var derivationPaths: [PublicKey: DerivationPath]
        /// The x-only internal key (`PSBT_OUT_TAP_INTERNAL_KEY`).
        public internal(set) var tapInternalKey: PublicKey?
        /// The script tree's leaves, in depth-first order (`PSBT_OUT_TAP_TREE`).
        public internal(set) var tapTree: [TapTreeLeaf]?
        /// The origins of x-only keys (`PSBT_OUT_TAP_BIP32_DERIVATION`).
        public internal(set) var tapDerivationPaths: [PublicKey: TapKeySource]
        public internal(set) var proprietaryInfo: ProprietaryInfo

        private var additionalTypes: KeyedValues

        public var isEmpty: Bool {
            redeemScript == nil && witnessScript == nil && derivationPaths.isEmpty && tapInternalKey == nil
                && tapTree == nil && tapDerivationPaths.isEmpty && proprietaryInfo.isEmpty && additionalTypes.isEmpty
        }

        var map: PSBTMap {
            var entries: KeyedValues = [:]
            if let redeemScript {
                entries[.init(PSBTOutputKeyType.redeemScript)] = redeemScript.data
            }
            if let witnessScript {
                entries[.init(PSBTOutputKeyType.witnessScript)] = witnessScript.data
            }
            for (k, p) in derivationPaths {
                entries[.init(PSBTOutputKeyType.derivationPath, data: k.data)] = p.data
            }
            if let tapInternalKey {
                entries[.init(PSBTOutputKeyType.tapInternalKey)] = [UInt8](tapInternalKey.xOnlyData)
            }
            if let tapTree {
                entries[.init(PSBTOutputKeyType.tapTree)] = PartiallySignedTx.encode(tapTree)
            }
            for (k, source) in tapDerivationPaths {
                entries[.init(PSBTOutputKeyType.tapDerivationPath, data: [UInt8](k.xOnlyData))] =
                    PartiallySignedTx.encode(source)
            }
            var proprietaryTypes = KeyedValues()
            for (id, subkey) in proprietaryInfo {
                for (k, v) in subkey {
                    let keyData = ProprietarySuperKey(id: id, subkey: .init(type: k.type, data: k.data)).data
                    proprietaryTypes[.init(PSBTOutputKeyType.proprietary, data: keyData)] = v
                }
            }
            entries.merge(proprietaryTypes) { lhs, _ in lhs }
            entries.merge(additionalTypes) { lhs, _ in lhs }
            return .init(entries: entries)
        }

        public func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
            counter.count(map)
        }

        public func encode(into out: inout OutputRawSpan, format: Never?) throws {
            try map.encode(into: &out)
        }

        mutating func combine(with other: PartiallySignedTx.Out) {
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

    public init(
        _ tx: Transaction, xpubDerivations: [ExtendedKey: DerivationPath] = [:], proprietaryInfo: ProprietaryInfo = [:],
        ins: [In]? = nil, outs: [Out]? = nil
    ) throws(PartiallySignedTxError) {
        try self.init(
            tx, xpubDerivations: xpubDerivations, proprietaryInfo: proprietaryInfo, ins: ins, outs: outs,
            additionalTypes: [:])
    }

    private init(
        _ tx: Transaction, xpubDerivations: [ExtendedKey: DerivationPath], proprietaryInfo: ProprietaryInfo,
        ins: [In]? = nil, outs: [Out]? = nil, additionalTypes: KeyedValues
    ) throws(PartiallySignedTxError) {
        let ins = if let ins { ins } else { [In](repeating: In(), count: tx.ins.count) }
        let outs = if let outs { outs } else { [Out](repeating: Out(), count: tx.outs.count) }
        // BIP174's creator: the transaction is unsigned, with an input and output map for each of its own.
        guard tx.ins.allSatisfy({ $0.script == .empty }) else { throw .unlockScriptNonEmpty }
        guard tx.ins.allSatisfy({ $0.witness.stack.isEmpty }) else { throw .witnessNonEmpty }
        guard ins.count == tx.ins.count else { throw .inputMapCountMismatch }
        guard outs.count == tx.outs.count else { throw .outputMapCountMismatch }
        unsignedTx = tx
        self.xpubDerivations = xpubDerivations
        self.proprietaryInfo = proprietaryInfo
        self.ins = ins
        self.outs = outs
        self.additionalTypes = additionalTypes
        for i in unsignedTx.ins.indices {
            let input = unsignedTx.ins[i]
            if let prevoutTx = ins[i].prevoutTx {
                guard input.outpoint.txID == prevoutTx.id else {
                    throw .transactionIDMismatch
                }
            }
        }
    }

    public init(parsing input: inout ParserSpan, format: Never?) throws(PartiallySignedTxError) {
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
        do {
            globalMap = try .init(parsing: &input)
        } catch PSBTMapError.duplicateKey {
            throw .duplicateKey
        } catch {
            throw .invalidOrMissingGlobalMap
        }

        var tx = Transaction?.none
        var version = Version?.none
        var xpubDerivations = [ExtendedKey: DerivationPath]()
        var proprietaryInfo: ProprietaryInfo = [:]
        var additionalTypes: KeyedValues = [:]
        for (k, v) in globalMap.entries {
            switch k.type {
            case PSBTGlobalKeyType.unsignedTx.rawValue:
                guard k.data.isEmpty else {
                    throw .invalidUnsignedTransactionKey
                }
                guard let unsignedTx = Self.decode(Transaction.self, v, format: .noWitness) else {
                    throw .invalidUnsignedTransaction
                }
                tx = unsignedTx
            case PSBTGlobalKeyType.xpub.rawValue:
                guard let xpub = Self.decode(ExtendedKey.self, k.data), !xpub.hasSecretKey else {
                    throw .invalidExtendedPublicKey
                }
                guard v.count == (xpub.depth + 1) * MemoryLayout<UInt32>.size, let path = try? DerivationPath(v) else {
                    throw .invalidPublicKeyDerivation
                }
                xpubDerivations[xpub] = path
            case PSBTGlobalKeyType.version.rawValue:
                guard k.data.isEmpty else {
                    throw .invalidUnsignedVersionKey
                }
                guard v.count == 4 else { throw .invalidVersionEncoding }
                // Four bytes that aren't a version this implementation knows.
                guard let knownVersion = try? Version(v) else { throw .unsupportedVersion }
                version = knownVersion
            case PSBTGlobalKeyType.proprietary.rawValue:
                guard let key = try? ProprietarySuperKey(k.data) else { throw .invalidProprietaryKey }
                if proprietaryInfo[key.id] == nil { proprietaryInfo[key.id] = [:] }
                proprietaryInfo[key.id]![.init(key.subkey)] = v
            default:
                additionalTypes[k] = v
            }
        }

        /// Unsigned Transaction.
        guard let tx else {
            throw .missingUnsignedTransaction
        }
        guard tx.ins.allSatisfy({ $0.script == .empty }) else {
            throw .unlockScriptNonEmpty
        }
        guard tx.ins.allSatisfy({ $0.witness.stack.isEmpty }) else {
            throw .witnessNonEmpty
        }

        // PSBT Version Number
        // Version will be required in V2: `guard let versionValue = globalMap.values[Version.key] else { throw .missingVersion }`
        if let version {
            guard version == .v0 else {
                throw .invalidVersion // Only v0 supported for now
            }
        }

        var ins: [In] = []
        for _ in tx.ins {
            ins.append(try In(parsing: &input, format: nil))
        }

        var outs: [Out] = []
        for _ in tx.outs {
            outs.append(try Out(parsing: &input, format: nil))
        }
        // A PSBT ends with its last output map.
        guard input.isEmpty else { throw .extraDataAfterOutputMaps }
        try self.init(
            tx, xpubDerivations: xpubDerivations, proprietaryInfo: proprietaryInfo, ins: ins, outs: outs,
            additionalTypes: additionalTypes)
    }

    public let version = Version.v0
    public let unsignedTx: Transaction
    public internal(set) var xpubDerivations: [ExtendedKey: DerivationPath]
    public internal(set) var proprietaryInfo: ProprietaryInfo
    public internal(set) var ins: [In]
    public internal(set) var outs: [Out]

    var additionalTypes: KeyedValues

    public var state: PartiallySignedTxState {
        .created
    }

    public func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(Self.magic)
        counter.count(globalMap)
        for input in ins {
            counter.count(input)
        }
        for out in outs {
            counter.count(out)
        }
    }

    public func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(contentsOf: Self.magic)
        try globalMap.encode(into: &out)
        try ins.encode(into: &out, format: (.unprefixed, nil))
        try outs.encode(into: &out, format: (.unprefixed, nil))
    }

    public mutating func update(input i: Int, _ tx: Transaction) {
        ins[i].prevoutTx = tx
    }

    public mutating func update(input i: Int, _ out: TransactionOutput) {
        ins[i].witnessPrevout = out
    }

    public mutating func update(input i: Int, redeemScript: Script) {
        ins[i].redeemScript = redeemScript
    }

    public mutating func update(input i: Int, witnessScript: Script) {
        ins[i].witnessScript = witnessScript
    }

    public mutating func update(input i: Int, _ key: PublicKey, _ path: DerivationPath) {
        ins[i].derivationPaths[key] = path
    }

    /// Sets the sighash type of input `i`'s signatures (`PSBT_IN_SIGHASH_TYPE`); `nil` is `SIGHASH_DEFAULT`.
    public mutating func update(input i: Int, _ sighashType: SighashType?) {
        ins[i].sighashType = UInt32(sighashType?.value ?? 0)
    }

    /// Checks every input as ``checkForSigning(input:)`` does.
    public func checkForSigning() throws(PartiallySignedTxError) {
        for i in ins.indices { try checkForSigning(input: i) }
    }

    /// Checks what BIP174's signer must before signing input `i`: that its previous transaction is the one the
    /// input spends, that its scripts are those of the output it spends, and that a witness previous output is
    /// a segwit one.
    public func checkForSigning(input i: Int) throws(PartiallySignedTxError) {
        let input = unsignedTx.ins[i]
        let psbtIn = ins[i]
        if let prevoutTx = psbtIn.prevoutTx {
            guard prevoutTx.id == input.outpoint.txID else { throw .transactionIDMismatch }
            guard input.outpoint.out < prevoutTx.outs.count else { throw .invalidInputPreviousTransaction }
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
            if let prevoutTx = psbtIn.prevoutTx {
                let prevout = prevoutTx.outs[input.outpoint.out]
                guard prevout == witnessPrevout else {
                    throw .invalidInputPreviousOutput
                }
            }
        } else {
            // A witness previous output was _not_ provided.
            guard let prevoutTx = psbtIn.prevoutTx else {
                throw .missingPreviousOutput
            }
            let prevout = prevoutTx.outs[input.outpoint.out]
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
    public mutating func sign(input i: Int, using secretKey: SecretKey) throws(PartiallySignedTxError) {
        try checkForSigning(input: i)
        if let (version, _) = try prevout(i).script.witnessVersionProgram, version == 1 {
            try signTaproot(input: i, using: secretKey)
            return
        }
        try signECDSA(input: i, using: secretKey)
    }

    public mutating func update(out i: Int, _ key: PublicKey, _ path: DerivationPath) {
        outs[i].derivationPaths[key] = path
    }

    /// Merges `other`'s fields into this PSBT (BIP174's combiner), keeping this PSBT's value of a field both have.
    ///
    /// - Throws: `combiningDifferentTransactions` when `other` is for another transaction or of another version.
    public mutating func combine(with other: PartiallySignedTx) throws(PartiallySignedTxError) {
        guard unsignedTx == other.unsignedTx, version == other.version else { throw .combiningDifferentTransactions }
        xpubDerivations.merge(other.xpubDerivations) { (current, _) in current }
        proprietaryInfo.merge(other.proprietaryInfo) { (current, _) in current }
        additionalTypes.merge(other.additionalTypes) { (current, _) in current }
        for i in ins.indices {
            ins[i].combine(with: other.ins[i])
        }
        for i in outs.indices {
            outs[i].combine(with: other.outs[i])
        }
    }

    /// The network transaction, with every input's final script signature and witness (BIP174's extractor).
    ///
    /// - Throws: `unfinalizedInput(i)` when input `i` has neither (see ``finalize(allowMalleable:)``).
    public func extractTx() throws(PartiallySignedTxError) -> Transaction {
        if let i = ins.firstIndex(where: { $0.finalScriptSig == nil && $0.finalScriptWitness == nil }) {
            throw .unfinalizedInput(i)
        }
        var tx = unsignedTx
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
        entries[.init(PSBTGlobalKeyType.unsignedTx)] = unsignedTx.data
        for (xpub, path) in xpubDerivations {
            entries[.init(PSBTGlobalKeyType.xpub, data: xpub.data)] = path.data
        }
        if version != .v0 {
            entries[.init(PSBTGlobalKeyType.version)] = version.data
        }
        var proprietaryTypes = KeyedValues()
        for (id, subkey) in proprietaryInfo {
            for (k, v) in subkey {
                let keyData = ProprietarySuperKey(id: id, subkey: .init(type: k.type, data: k.data)).data
                proprietaryTypes[.init(PSBTGlobalKeyType.proprietary, data: keyData)] = v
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
