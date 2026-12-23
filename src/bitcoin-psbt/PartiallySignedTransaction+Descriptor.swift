import BitcoinBase
import BitcoinCrypto
public import BitcoinMiniscript
public import BitcoinWallet
import Crypto

// MARK: Updater

extension PartiallySignedTransaction {
    /// Adds what signers and the finalizer need to spend an input, from the descriptor of the output it spends.
    ///
    /// For a `wsh()` descriptor it adds the witness script, and for a `tr()` descriptor the internal key, merkle
    /// root and leaf scripts; for any descriptor, the BIP32 origins of its keys.
    ///
    /// ```swift
    /// let descriptor = try Descriptor(parsing: "wpkh(\(xpub)/0/*)").derived(at: 7)
    /// try psbt.update(input: 0, with: descriptor)
    /// ```
    ///
    /// - Parameters:
    ///   - i: The index of the input.
    ///   - descriptor: The descriptor of the output the input spends, with every key standing for one public key.
    /// - Throws: ``PartiallySignedTransactionError/descriptorNotDefinite`` when a key of the descriptor doesn't stand for one public key, as a
    ///   ranged key before it's derived; ``PartiallySignedTransactionError/descriptorMismatch`` when the input spends an output with another
    ///   script.
    public mutating func update(input i: Int, with descriptor: Descriptor) throws(PartiallySignedTransactionError) {
        guard let script = descriptor.outputScript else { throw .descriptorNotDefinite }
        if let prevout = try? prevout(i), prevout.script != script { throw .descriptorMismatch }
        if case .wsh(let miniscript) = descriptor, let miniscript = miniscript.miniscript {
            ins[i].witnessScript = Script(miniscript.evaluated)
        }
        if descriptor.tapInternalKey != nil {
            ins[i].tapInternalKey = descriptor.tapInternalKey
            // The descriptor computes the merkle root and control blocks, which are valid.
            ins[i].tapMerkleRoot = descriptor.tapMerkleRoot.map { TapNodeHash($0)! }
            for leaf in descriptor.tapLeaves {
                ins[i].tapLeafScripts[ControlBlock(leaf.controlBlock)!] = TapLeafScript(script: leaf.script)
            }
            ins[i].tapDerivationPaths.merge(Self.tapKeySources(descriptor)) { _, new in new }
        } else {
            ins[i].derivationPaths.merge(Self.keySources(descriptor)) { _, new in new }
        }
    }

    /// Adds what a wallet needs to recognize an output as its own, as change, from the output's descriptor.
    ///
    /// For a `wsh()` descriptor it adds the witness script, and for a `tr()` descriptor the internal key and
    /// script tree; for any descriptor, the BIP32 origins of its keys.
    ///
    /// - Parameters:
    ///   - i: The index of the output.
    ///   - descriptor: The descriptor of the output, with every key standing for one public key.
    /// - Throws: ``PartiallySignedTransactionError/descriptorNotDefinite`` when a key of the descriptor doesn't stand for one public key;
    ///   ``PartiallySignedTransactionError/descriptorMismatch`` when the output has another script.
    public mutating func update(output i: Int, with descriptor: Descriptor) throws(PartiallySignedTransactionError) {
        guard let script = descriptor.outputScript else { throw .descriptorNotDefinite }
        guard outs[i].script == script else { throw .descriptorMismatch }
        if case .wsh(let miniscript) = descriptor, let miniscript = miniscript.miniscript {
            outs[i].witnessScript = Script(miniscript.evaluated)
        }
        if descriptor.tapInternalKey != nil {
            outs[i].tapInternalKey = descriptor.tapInternalKey
            let leaves = descriptor.tapLeaves
            outs[i].tapTree = leaves.isEmpty ? nil : leaves.map { TapTreeLeaf(depth: $0.depth, script: $0.script) }
            outs[i].tapDerivationPaths.merge(Self.tapKeySources(descriptor)) { _, new in new }
        } else {
            outs[i].derivationPaths.merge(Self.keySources(descriptor)) { _, new in new }
        }
    }

    private static func keySources(_ descriptor: Descriptor) -> [PublicKey: DerivationPath] {
        var sources = [PublicKey: DerivationPath]()
        for key in descriptor.keys {
            if let publicKey = (try? key.resolved()) ?? nil, let source = key.keySource { sources[publicKey] = source }
        }
        return sources
    }

    /// The origins of the x-only keys of a `tr()` descriptor, with the leaves each is used in.
    private static func tapKeySources(_ descriptor: Descriptor) -> [PublicKey: TapKeySource] {
        guard case .tr(let internalKey, let tree) = descriptor else { return [:] }
        var leafHashes = [PublicKey: [TapLeafHash]]()
        var paths = [PublicKey: DerivationPath]()
        func add(_ key: DescriptorKey, leafHash: TapLeafHash?) {
            guard let publicKey = (try? key.resolved()) ?? nil, let path = key.keySource,
                let xOnly = PublicKey(xOnly: [UInt8](publicKey.xOnlyData))
            else { return }
            paths[xOnly] = path
            leafHashes[xOnly, default: []] += leafHash.map { [$0] } ?? []
        }
        add(internalKey, leafHash: nil)
        for (leaf, tapLeaf) in zip(tree?.leaves ?? [], descriptor.tapLeaves) {
            for key in leaf.keys { add(key, leafHash: TapLeafHash(tapLeaf.leafHash)!) }
        }
        return paths.reduce(into: [:]) { sources, entry in
            sources[entry.key] = TapKeySource(leafHashes: leafHashes[entry.key] ?? [], path: entry.value)
        }
    }

    /// The output input `i` spends.
    func prevout(_ i: Int) throws(PartiallySignedTransactionError) -> TransactionOutput {
        if let witnessPreviousOutput = ins[i].witnessPreviousOutput { return witnessPreviousOutput }
        if let previousTransaction = ins[i].previousTransaction {
            let out = ins[i].outpoint.out
            guard out < previousTransaction.outs.count else { throw .previousTransactionMissingOutput }
            return previousTransaction.outs[out]
        }
        throw .missingPreviousOutput
    }
}

// MARK: Finalizer

/// Why the input finalizer couldn't finalize an input of a PSBT.
///
/// ``PartiallySignedTransaction/finalize(allowMalleable:)`` returns one for each input it couldn't finalize, and
/// ``PartiallySignedTransaction/finalize(input:allowMalleable:)`` throws it.
public enum FinalizationError: Error, Equatable, Sendable {
    /// Neither the output the input spends nor the transaction it's in is known.
    case missingPreviousOutput
    /// A script the input needs is missing: the redeem script or witness script of a script-hash output, or
    /// the leaf scripts of a taproot output without a key-path signature.
    case missingScript
    /// The redeem script or witness script doesn't hash to the one the output commits to.
    case wrongScript
    /// A script that isn't a standard output script, a multisig script, or Miniscript in its canonical
    /// encoding.
    case unsupportedScript
    /// What the input has doesn't satisfy its script: `unavailable` when signatures,
    /// preimages or timelocks are missing, or `malleable` when the only satisfactions are
    /// ones a third party could change.
    case satisfaction(SatisfactionError)
    /// A signature's sighash type isn't the input's ``PartiallySignedTransaction/Input/sighashType``.
    case sighashTypeMismatch
}

extension FinalizationError: CustomStringConvertible {
    /// Why the input couldn't be finalized, in a phrase: "the input lacks signatures, preimages or timelocks its
    /// script needs".
    public var description: String {
        switch self {
        case .missingPreviousOutput: "the output the input spends is unknown"
        case .missingScript: "the input lacks a script it needs: a redeem script, witness script or leaf script"
        case .wrongScript: "the input's redeem script or witness script isn't the one the output commits to"
        case .unsupportedScript: "the input's script isn't a standard script, a multisig script or Miniscript"
        case .satisfaction(.unavailable): "the input lacks signatures, preimages or timelocks its script needs"
        case .satisfaction(.malleable): "the input's script has only satisfactions a third party could change"
        case .sighashTypeMismatch: "a signature's sighash type isn't the input's sighash type"
        }
    }
}

extension PartiallySignedTransaction {
    /// Finalizes every input that can be finalized, as BIP174's input finalizer does.
    ///
    /// For each input not yet final, the finalizer builds its ``Input/finalScriptSig`` and
    /// ``Input/finalScriptWitness`` from its signatures, preimages and scripts. It then clears the fields signers
    /// needed, keeping the output it spends and its proprietary and unknown fields.
    ///
    /// ```swift
    /// let failures = psbt.finalize()
    /// if failures.isEmpty {
    ///     let transaction = try psbt.extractTransaction()
    /// }
    /// ```
    ///
    /// Standard output scripts and multisig scripts are finalized with their signatures. Witness scripts and
    /// taproot leaf scripts are satisfied as Miniscript, with the smallest witness a third party can't change; for
    /// a taproot input, by the key path when it has a key-path signature, or else by its cheapest leaf. Timelocks
    /// are satisfied when the unsigned transaction's lock time and the input's sequence allow them. An input with a
    /// ``Input/sighashType`` isn't finalized while one of its signatures has another.
    ///
    /// - Parameter allowMalleable: Whether to accept a satisfaction a third party could change when there's no
    ///   other.
    /// - Returns: The inputs that couldn't be finalized, by index, with why; empty when every input is final.
    @discardableResult
    public mutating func finalize(allowMalleable: Bool = false) -> [Int: FinalizationError] {
        var failures = [Int: FinalizationError]()
        for i in ins.indices where ins[i].finalScriptSig == nil && ins[i].finalScriptWitness == nil {
            do throws(FinalizationError) {
                try finalize(input: i, allowMalleable: allowMalleable)
            } catch {
                failures[i] = error
            }
        }
        return failures
    }

    /// Finalizes one input.
    ///
    /// See ``finalize(allowMalleable:)``.
    ///
    /// - Parameters:
    ///   - i: The index of the input.
    ///   - allowMalleable: Whether to accept a satisfaction a third party could change when there's no other.
    /// - Throws: Why the input couldn't be finalized.
    public mutating func finalize(input i: Int, allowMalleable: Bool = false) throws(FinalizationError) {
        guard let prevout = try? prevout(i) else { throw .missingPreviousOutput }
        guard signaturesMatchSighashType(input: i) else { throw .sighashTypeMismatch }
        // Without a lock time, no timelock can be satisfied.
        let tx = try? unsignedTransaction
        let (scriptSig, witness) = try finalScripts(i, prevout.script, tx, allowMalleable)
        // BIP370's fields stay: the extractor constructs the transaction from them.
        ins[i].finalScriptSig = scriptSig
        ins[i].finalScriptWitness = witness
        ins[i].partialSignatures = [:]
        ins[i].sighashType = nil
        ins[i].redeemScript = nil
        ins[i].witnessScript = nil
        ins[i].derivationPaths = [:]
        ins[i].ripemd160Preimages = []
        ins[i].sha256Preimages = []
        ins[i].hash160Preimages = []
        ins[i].hash256Preimages = []
        ins[i].tapKeySignature = nil
        ins[i].tapScriptSignatures = [:]
        ins[i].tapLeafScripts = [:]
        ins[i].tapDerivationPaths = [:]
        ins[i].tapInternalKey = nil
        ins[i].tapMerkleRoot = nil
    }

    /// Whether every signature of input `i` has its `PSBT_IN_SIGHASH_TYPE`, when it has one.
    private func signaturesMatchSighashType(input i: Int) -> Bool {
        guard let sighashType = ins[i].sighashType else { return true }
        let input = ins[i]
        // An ECDSA signature ends in its sighash type; a 64-byte Schnorr signature is SIGHASH_DEFAULT's.
        let ecdsa = input.partialSignatures.values.map { UInt32($0.data.last ?? 0) }
        let schnorr = ([input.tapKeySignature].compactMap(\.self) + input.tapScriptSignatures.values).map {
            $0.sighashType.map { UInt32($0.value) } ?? 0
        }
        return (ecdsa + schnorr).allSatisfy { $0 == sighashType.rawValue }
    }

    private func finalScripts(_ i: Int, _ script: Script, _ tx: Transaction?, _ allowMalleable: Bool)
        throws(FinalizationError)
        -> (Script?, Transaction.Witness?)
    {
        let input = ins[i]
        var program = script
        var scriptSig = Script?.none
        if script.isPayToScriptHash {
            guard let redeemScript = input.redeemScript else { throw .missingScript }
            guard Script.payToScriptHash(redeemScript) == script else { throw .wrongScript }
            guard redeemScript.isSegwit else {
                return (Script(try legacySatisfaction(i, redeemScript) + [.pushBytes(redeemScript.data)]), nil)
            }
            program = redeemScript
            scriptSig = [.pushBytes(redeemScript.data)]
        }
        guard let (version, witnessProgram) = program.witnessVersionProgram else {
            return (Script(try legacySatisfaction(i, script)), nil)
        }
        switch (version, witnessProgram.count) {
        case (0, 20):
            guard let (key, signature) = signature(i, keyHash: witnessProgram) else {
                throw .satisfaction(.unavailable)
            }
            return (scriptSig, .init([signature, key.data]))
        case (0, 32):
            guard let witnessScript = input.witnessScript else { throw .missingScript }
            guard Script.payToWitnessScriptHash(witnessScript) == program else { throw .wrongScript }
            let keys = Array(input.partialSignatures.keys) + Array(input.derivationPaths.keys)
            let miniscript = try Self.miniscript(witnessScript, .p2wsh, keys)
            let satisfier = satisfier(i, tx, signatures: input.partialSignatures.mapValues(\.data))
            let satisfaction = try Self.satisfy(miniscript, satisfier, allowMalleable)
            return (scriptSig, .init(satisfaction.witness + [witnessScript.data]))
        case (1, 32) where scriptSig == nil:
            return (nil, .init(try taprootWitness(i, tx, allowMalleable)))
        default:
            throw .unsupportedScript
        }
    }

    /// The smallest taproot witness: the key path with its signature, or the cheapest leaf.
    private func taprootWitness(_ i: Int, _ tx: Transaction?, _ allowMalleable: Bool) throws(FinalizationError)
        -> [[UInt8]]
    {
        let input = ins[i]
        if let signature = input.tapKeySignature { return [signature.data] }
        guard !input.tapLeafScripts.isEmpty else { throw .missingScript }
        let keys = input.tapScriptSignatures.keys.map(\.key) + Array(input.tapDerivationPaths.keys)
        var best = [[UInt8]]?.none
        var failure = FinalizationError.satisfaction(.unavailable)
        for (controlBlock, leaf) in input.tapLeafScripts where leaf.leafVersion == 0xc0 {
            let leafHash = TapLeafHash(leafVersion: leaf.leafVersion, script: leaf.script)
            var signatures = [PublicKey: [UInt8]]()
            for (key, signature) in input.tapScriptSignatures where key.leafHash == leafHash {
                signatures[key.key] = signature.data
            }
            do throws(FinalizationError) {
                let miniscript = try Self.miniscript(leaf.script, .tapscript, keys)
                let satisfier = satisfier(i, tx, signatures: signatures)
                let satisfaction = try Self.satisfy(miniscript, satisfier, allowMalleable)
                let witness = satisfaction.witness + [leaf.script.data, controlBlock.data]
                if best.map({ Self.size($0) > Self.size(witness) }) ?? true { best = witness }
            } catch {
                if error == .satisfaction(.malleable) || failure == .satisfaction(.unavailable) { failure = error }
            }
        }
        guard let best else { throw failure }
        return best
    }

    private static func size(_ witness: [[UInt8]]) -> Int { witness.reduce(0) { $0 + $1.count } }

    private static func miniscript(_ script: Script, _ context: Miniscript.Context, _ keys: [PublicKey])
        throws(FinalizationError) -> Miniscript
    {
        do throws(ParseError) {
            return try Miniscript(decoding: script, context: context, keys: keys)
        } catch {
            throw .unsupportedScript
        }
    }

    private static func satisfy(_ miniscript: Miniscript, _ satisfier: Satisfier, _ allowMalleable: Bool)
        throws(FinalizationError) -> Satisfaction
    {
        do throws(SatisfactionError) {
            return try miniscript.satisfaction(using: satisfier, allowMalleable: allowMalleable)
        } catch {
            throw .satisfaction(error)
        }
    }

    /// A satisfier with the input's preimages and the timelocks of the unsigned transaction `tx`, where they apply.
    private func satisfier(_ i: Int, _ tx: Transaction?, signatures: [PublicKey: [UInt8]]) -> Satisfier {
        let input = ins[i]
        let preimages = input.sha256Preimages.union(input.hash256Preimages).union(input.ripemd160Preimages)
            .union(input.hash160Preimages)
        guard let tx else { return Satisfier(signatures: signatures, preimages: Array(preimages)) }
        let sequence = tx.ins[i].sequence.sequenceValue
        return Satisfier(
            signatures: signatures, preimages: Array(preimages),
            // Relative timelocks need version 2; absolute ones an input that isn't final.
            sequence: tx.version >= .v2 ? sequence : nil,
            lockTime: sequence != 0xffff_ffff ? tx.locktime.locktimeValue : nil)
    }

    /// The signature of the key with HASH160 `hash`.
    private func signature(_ i: Int, keyHash hash: [UInt8]) -> (PublicKey, [UInt8])? {
        ins[i].partialSignatures.first { [UInt8](Hash160.hash(data: $0.key.data)) == hash }.map {
            ($0.key, $0.value.data)
        }
    }

    /// The script signature operations of a legacy pay-to-pubkey, pay-to-pubkey-hash or multisig script.
    private func legacySatisfaction(_ i: Int, _ script: Script) throws(FinalizationError) -> [Script.Operation] {
        let ops = script.ops
        if ops.count == 2, case .pushBytes(let data) = ops[0], ops[1] == .checkSig, let key = PublicKey(data) {
            guard let signature = ins[i].partialSignatures[key] else { throw .satisfaction(.unavailable) }
            return [.pushBytes(signature.data)]
        }
        if script.isPayToPubkeyHash, case .pushBytes(let hash) = ops[2] {
            guard let (key, signature) = signature(i, keyHash: hash) else { throw .satisfaction(.unavailable) }
            return [.pushBytes(signature), .pushBytes(key.data)]
        }
        if script.isPayToMultisig, case .constant(let k) = ops[0] {
            // Signatures in the order of their keys.
            let signatures = ops.dropFirst().dropLast(2).compactMap { op -> [UInt8]? in
                guard case .pushBytes(let data) = op, let key = PublicKey(data) else { return nil }
                return ins[i].partialSignatures[key]?.data
            }
            guard signatures.count >= k else { throw .satisfaction(.unavailable) }
            return [.zero] + signatures.prefix(Int(k)).map { .pushBytes($0) }
        }
        throw .unsupportedScript
    }
}

// MARK: Signer

extension PartiallySignedTransaction {
    /// Signs a legacy or segwit v0 input whose script has the key or its hash, as BIP174's simple signer does;
    /// adds nothing when the key isn't in the script, or the script is of a kind it doesn't sign.
    ///
    /// Call after ``checkForSigning()``, which checks the redeem and witness scripts against the previous output.
    mutating func signECDSA(input i: Int, using secretKey: SecretKey) throws(PartiallySignedTransactionError) {
        let prevout = try prevout(i)
        let key = secretKey.publicKey
        let keyHash = [UInt8](Hash160.hash(data: key.data))
        func hasKey(_ script: Script) -> Bool {
            script.ops.contains(.pushBytes(key.data)) || script.ops.contains(.pushBytes(keyHash))
        }
        let sighashType = try ecdsaSighashType(input: i)
        let unsignedTransaction = try unsignedTransaction
        // The redeem script stands for a pay-to-script-hash output.
        let script = prevout.script.isPayToScriptHash ? ins[i].redeemScript ?? prevout.script : prevout.script
        let sighash: [UInt8]
        if let witnessPreviousOutput = ins[i].witnessPreviousOutput {
            guard let (version, program) = script.witnessVersionProgram, version == 0 else { return }
            let scriptCode: [UInt8]
            if program.count == 20 {
                guard program == keyHash else { return }
                scriptCode = Script.segwitPKHScriptCode(keyHash).data
            } else if program.count == 32, let witnessScript = ins[i].witnessScript, hasKey(witnessScript) {
                scriptCode = witnessScript.data
            } else {
                return
            }
            sighash =
                try signatureHash { () throws(SignatureHash.Error) in
                    try SignatureHash.Segwit(
                    tx: unsignedTransaction, input: i, sighashType: sighashType, scriptCode: scriptCode,
                    prevout: witnessPreviousOutput
                ).data
                }
        } else {
            guard hasKey(script) else { return }
            sighash = try signatureHash { () throws(SignatureHash.Error) in
                try SignatureHash(tx: unsignedTransaction, input: i, sighashType: sighashType, scriptCode: script.data)
                    .data
            }
        }
        ins[i].partialSignatures[key] = ECDSASignature.Extended(secretKey.ecdsaSignature(forHash: sighash), sighashType: sighashType)
    }

    /// Signs a taproot input by its key path and every leaf with the key (BIP371).
    mutating func signTaproot(input i: Int, using secretKey: SecretKey) throws(PartiallySignedTransactionError) {
        // BIP341 signatures commit to every input's previous output.
        var prevouts = [TransactionOutput]()
        for j in ins.indices { prevouts.append(try prevout(j)) }
        let sighashType = try taprootSighashType(input: i)
        let unsignedTransaction = try unsignedTransaction
        let key = secretKey.taprootInternalKey
        if let internalKey = ins[i].tapInternalKey, internalKey == key {
            guard let tweaked = secretKey.xOnlyTweaked(by: key.tapTweak(merkleRoot: ins[i].tapMerkleRoot?.data ?? [])) else {
                preconditionFailure("A BIP341 tweak, a tagged hash, is invalid with negligible probability")
            }
            let sighash = try signatureHash { () throws(SignatureHash.Error) in
                try SignatureHash.Taproot(tx: unsignedTransaction, input: i, sighashType: sighashType, prevouts: prevouts)
            }
            ins[i].tapKeySignature = SchnorrSignature.Extended(
                tweaked.schnorrSignature(forHash: sighash.data), sighashType: sighashType)
        }
        let xOnly = [UInt8](key.xOnlyData)
        for leaf in ins[i].tapLeafScripts.values
        where leaf.leafVersion == 0xc0 && leaf.script.ops.contains(.pushBytes(xOnly)) {
            let leafHash = TapLeafHash(leafVersion: leaf.leafVersion, script: leaf.script)
            let sighash = try signatureHash { () throws(SignatureHash.Error) in
                try SignatureHash.Taproot(
                    tx: unsignedTransaction, input: i, sighashType: sighashType, prevouts: prevouts,
                    tapscriptExtension: .init(tapLeafHash: leafHash.data))
            }
            ins[i].tapScriptSignatures[.init(key: key, leafHash: leafHash)] = SchnorrSignature.Extended(
                secretKey.schnorrSignature(forHash: sighash.data), sighashType: sighashType)
        }
    }
}

/// Computes a signature hash for an input whose index and previous outputs the signer has already checked, so
/// the only error left is a `SIGHASH_SINGLE` without its output.
private func signatureHash<T>(
    _ body: () throws(SignatureHash.Error) -> T
) throws(PartiallySignedTransactionError) -> T {
    do {
        return try body()
    } catch .noOutputForSingle {
        throw .noOutputForSighashSingle
    } catch {
        preconditionFailure("The signer checks the input index and previous outputs before signing: \(error)")
    }
}

// MARK: Sighash types

extension PartiallySignedTransaction {
    /// The sighash type of input `i`'s ECDSA signatures: its `PSBT_IN_SIGHASH_TYPE`, or `SIGHASH_ALL`.
    ///
    /// - Throws: `unsupportedSighashType` when the field isn't a sighash type of ECDSA signatures.
    func ecdsaSighashType(input i: Int) throws(PartiallySignedTransactionError) -> SighashType {
        switch ins[i].sighashType {
        case nil: return .all
        case .sighash(let sighashType): return sighashType
        case .default, .unknown: throw .unsupportedSighashType
        }
    }

    /// The sighash type of input `i`'s Schnorr signatures: its `PSBT_IN_SIGHASH_TYPE`, where `nil` (as without
    /// one) is `SIGHASH_DEFAULT`.
    ///
    /// - Throws: `unsupportedSighashType` when the field isn't a sighash type of BIP341 signatures.
    func taprootSighashType(input i: Int) throws(PartiallySignedTransactionError) -> SighashType? {
        switch ins[i].sighashType {
        case nil, .default: return nil
        case .sighash(let sighashType): return sighashType
        case .unknown: throw .unsupportedSighashType
        }
    }
}
