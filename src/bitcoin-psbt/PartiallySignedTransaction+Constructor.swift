public import struct BitcoinBase.Transaction

// MARK: Transaction modifiable flags

extension PartiallySignedTransaction {
    /// What constructors may change in a version 2 PSBT: the flags of `PSBT_GLOBAL_TX_MODIFIABLE` (BIP370).
    ///
    /// The creator sets the flags, signers clear those their signatures don't allow, and constructors clear them
    /// once done with ``PartiallySignedTransaction/disallowModifying(_:)``. Bits BIP370 doesn't define are kept as
    /// they are.
    public struct Modifiable: OptionSet, Hashable, Sendable {
        /// Creates flags from the field's byte.
        public init(rawValue: UInt8) {
            self.rawValue = rawValue
        }

        /// The field's byte.
        public let rawValue: UInt8

        /// Inputs may be added and removed (bit 0).
        public static let inputs = Self(rawValue: 1 << 0)
        /// Outputs may be added and removed (bit 1).
        public static let outputs = Self(rawValue: 1 << 1)
        /// Some input has a `SIGHASH_SINGLE` signature, so that input and the output at its index must keep their
        /// index (bit 2).
        public static let hasSighashSingle = Self(rawValue: 1 << 2)
    }
}

// MARK: Lock time

extension PartiallySignedTransaction {
    /// The transaction's lock time.
    ///
    /// A version 0 PSBT's lock time is its unsigned transaction's. A version 2 PSBT's is determined as BIP370
    /// says: without inputs that require a lock time it's ``fallbackLocktime``, or `0`; otherwise it's the latest
    /// lock time the inputs require, of a kind they all allow. Inputs without required lock times allow both kinds,
    /// as do those with both, and when every input allows both, it's a block height.
    ///
    /// - Throws: ``PartiallySignedTransactionError/indeterminateLocktime`` when one input requires only a time and another only a block height.
    public var locktime: Transaction.Locktime {
        get throws(PartiallySignedTransactionError) {
            try Self.locktime(ins, fallback: fallbackLocktime)
        }
    }

    static func locktime(_ ins: [Input], fallback: Transaction.Locktime?) throws(PartiallySignedTransactionError)
        -> Transaction.Locktime
    {
        let requiring = ins.filter { $0.requiredTimeLocktime != nil || $0.requiredHeightLocktime != nil }
        guard !requiring.isEmpty else { return fallback ?? .disabled }
        if requiring.allSatisfy({ $0.requiredHeightLocktime != nil }) {
            return .init(requiring.compactMap(\.requiredHeightLocktime?.locktimeValue).max()!)
        }
        if requiring.allSatisfy({ $0.requiredTimeLocktime != nil }) {
            return .init(requiring.compactMap(\.requiredTimeLocktime?.locktimeValue).max()!)
        }
        throw .indeterminateLocktime
    }

    static func checkRequiredLocktimes(_ input: Input) throws(PartiallySignedTransactionError) {
        if let time = input.requiredTimeLocktime, !Input.isTimeLocktime(time) { throw .invalidRequiredLocktime }
        if let height = input.requiredHeightLocktime, !Input.isHeightLocktime(height) { throw .invalidRequiredLocktime }
    }
}

// MARK: Constructor

extension PartiallySignedTransaction {
    /// Adds an input to a version 2 PSBT, after the others, as BIP370's constructor does.
    ///
    /// ```swift
    /// try psbt.appendInput(.init(outpoint: outpoint, witnessPrevout: previousOutput))
    /// ```
    ///
    /// - Parameter input: The input's map.
    /// - Throws: ``PartiallySignedTransactionError/requiresVersion2``; ``PartiallySignedTransactionError/inputsNotModifiable`` unless ``modifiable`` has
    ///   ``Modifiable/inputs``; ``PartiallySignedTransactionError/invalidRequiredLocktime`` for a required lock time out of its range;
    ///   ``PartiallySignedTransactionError/indeterminateLocktime`` for one of a kind other inputs don't allow;
    ///   ``PartiallySignedTransactionError/locktimeChangesSignedInputs`` when it would change the lock time inputs are signed with;
    ///   ``PartiallySignedTransactionError/transactionIDMismatch`` when its previous transaction isn't the one it spends from.
    public mutating func appendInput(_ input: Input) throws(PartiallySignedTransactionError) {
        try checkModifiable(.inputs)
        try Self.checkRequiredLocktimes(input)
        if let previousTransaction = input.previousTransaction, previousTransaction.id != input.outpoint.txID {
            throw .transactionIDMismatch
        }
        try checkLocktime(ins + [input])
        ins.append(input)
    }

    /// Adds an output to a version 2 PSBT, after the others, as BIP370's constructor does.
    ///
    /// ```swift
    /// try psbt.appendOutput(.init(value: 50_000, script: .payToWitnessPubkeyHash(publicKey)))
    /// ```
    ///
    /// - Parameter output: The output's map.
    /// - Throws: ``PartiallySignedTransactionError/requiresVersion2``; ``PartiallySignedTransactionError/outputsNotModifiable`` unless ``modifiable`` has
    ///   ``Modifiable/outputs``.
    public mutating func appendOutput(_ output: Output) throws(PartiallySignedTransactionError) {
        try checkModifiable(.outputs)
        outs.append(output)
    }

    /// Removes an input from a version 2 PSBT, as BIP370's constructor does.
    ///
    /// - Parameter i: The index of the input.
    /// - Returns: The removed input's map.
    /// - Throws: ``PartiallySignedTransactionError/requiresVersion2``; ``PartiallySignedTransactionError/inputsNotModifiable`` unless ``modifiable`` has
    ///   ``Modifiable/inputs``; ``PartiallySignedTransactionError/sighashSinglePairChanged`` when a later input may have a `SIGHASH_SINGLE`
    ///   signature, which removing the input would move; ``PartiallySignedTransactionError/locktimeChangesSignedInputs`` when it would change
    ///   the lock time inputs are signed with.
    @discardableResult
    public mutating func removeInput(at i: Int) throws(PartiallySignedTransactionError) -> Input {
        try checkModifiable(.inputs)
        if sighashSingleInputs.contains(where: { $0 > i }) { throw .sighashSinglePairChanged }
        var remaining = ins
        remaining.remove(at: i)
        try checkLocktime(remaining)
        return ins.remove(at: i)
    }

    /// Stops constructors from adding or removing inputs, outputs or both, as a constructor does once it's done
    /// with them (BIP370).
    ///
    /// ```swift
    /// try psbt.disallowModifying([.inputs, .outputs])
    /// ```
    ///
    /// A PSBT without ``modifiable`` flags stays without them.
    ///
    /// - Parameter flags: ``Modifiable/inputs``, ``Modifiable/outputs``, or both.
    /// - Throws: ``PartiallySignedTransactionError/requiresVersion2``.
    /// - Precondition: `flags` has no other flag; signatures set ``Modifiable/hasSighashSingle``.
    public mutating func disallowModifying(_ flags: Modifiable) throws(PartiallySignedTransactionError) {
        precondition(flags.isSubset(of: [.inputs, .outputs]), "Only inputs and outputs stop being modifiable")
        guard version == .v2 else { throw .requiresVersion2 }
        modifiable?.subtract(flags)
    }

    /// Removes an output from a version 2 PSBT, as BIP370's constructor does.
    ///
    /// - Parameter i: The index of the output.
    /// - Returns: The removed output's map.
    /// - Throws: ``PartiallySignedTransactionError/requiresVersion2``; ``PartiallySignedTransactionError/outputsNotModifiable`` unless ``modifiable`` has
    ///   ``Modifiable/outputs``; ``PartiallySignedTransactionError/sighashSinglePairChanged`` when an input at `i` or later may have a
    ///   `SIGHASH_SINGLE` signature, whose output removing this one would move.
    @discardableResult
    public mutating func removeOutput(at i: Int) throws(PartiallySignedTransactionError) -> Output {
        try checkModifiable(.outputs)
        if sighashSingleInputs.contains(where: { $0 >= i }) { throw .sighashSinglePairChanged }
        return outs.remove(at: i)
    }

    private func checkModifiable(_ flag: Modifiable) throws(PartiallySignedTransactionError) {
        guard version == .v2 else { throw .requiresVersion2 }
        guard modifiable?.contains(flag) ?? false else {
            throw flag == .inputs ? .inputsNotModifiable : .outputsNotModifiable
        }
    }

    /// Checks that inputs `ins` have a lock time, and the current one when some input is signed.
    private func checkLocktime(_ ins: [Input]) throws(PartiallySignedTransactionError) {
        let newLocktime = try Self.locktime(ins, fallback: fallbackLocktime)
        guard self.ins.contains(where: \.isSigned) else { return }
        guard (try? locktime) == newLocktime else { throw .locktimeChangesSignedInputs }
    }

    /// The inputs that may have a `SIGHASH_SINGLE` signature, when ``Modifiable/hasSighashSingle`` says some
    /// input has one: those with such a partial signature, and finalized ones, whose signatures are in scripts.
    private var sighashSingleInputs: [Int] {
        guard modifiable?.contains(.hasSighashSingle) ?? false else { return [] }
        return ins.indices.filter { i in
            let input = ins[i]
            if input.finalScriptSig != nil || input.finalScriptWitness != nil { return true }
            // An ECDSA signature ends in its sighash type, as does a 65-byte Schnorr signature.
            let ecdsa = input.partialSignatures.values.compactMap { $0.data.last }
            let schnorr = ([input.tapKeySignature].compactMap(\.self) + input.tapScriptSignatures.values).compactMap {
                $0.count == 65 ? $0[64] : nil
            }
            return (ecdsa + schnorr).contains { $0 & 0x1f == 0x03 }
        }
    }
}

// MARK: Version conversion

extension PartiallySignedTransaction {
    /// Converts the PSBT to another version, with the same transaction and fields.
    ///
    /// A version 0 PSBT becomes a version 2 PSBT that constructors can't change. A version 2 PSBT becomes a
    /// version 0 PSBT with its ``unsignedTransaction``; it loses its ``modifiable`` flags, and every input gets
    /// an explicit sequence.
    ///
    /// - Parameter version: The version to convert to.
    /// - Throws: ``PartiallySignedTransactionError/requiredLocktimesInV0`` for a version 2 PSBT with inputs that require lock times, which
    ///   version 0 PSBTs can't have; ``PartiallySignedTransactionError/indeterminateLocktime`` when its lock time can't be determined.
    public mutating func convert(to version: Version) throws(PartiallySignedTransactionError) {
        guard version != self.version else { return }
        if version == .v0 {
            guard ins.allSatisfy({ $0.requiredTimeLocktime == nil && $0.requiredHeightLocktime == nil }) else {
                throw .requiredLocktimesInV0
            }
            fallbackLocktime = fallbackLocktime ?? .disabled
            for i in ins.indices { ins[i].sequence = ins[i].sequence ?? .final }
            modifiable = nil
        }
        self.version = version
    }

    /// Returns this PSBT converted to another version, with the same transaction and fields.
    ///
    /// See ``convert(to:)``.
    ///
    /// - Parameter version: The version to convert to.
    /// - Returns: The converted PSBT.
    public func converted(to version: Version) throws(PartiallySignedTransactionError) -> PartiallySignedTransaction {
        var converted = self
        try converted.convert(to: version)
        return converted
    }
}
