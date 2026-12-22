public import struct BitcoinBase.Transaction

// MARK: Transaction modifiable flags

extension PartiallySignedTransaction {
    /// What constructors may change in a v2 PSBT (`PSBT_GLOBAL_TX_MODIFIABLE`, BIP370).
    ///
    /// Bits BIP370 doesn't define are kept as they are.
    public struct Modifiable: OptionSet, Hashable, Sendable {
        public init(rawValue: UInt8) {
            self.rawValue = rawValue
        }

        public let rawValue: UInt8

        /// Inputs may be added or removed (bit 0).
        public static let inputs = Self(rawValue: 1 << 0)
        /// Outputs may be added or removed (bit 1).
        public static let outputs = Self(rawValue: 1 << 1)
        /// Some input has a `SIGHASH_SINGLE` signature, whose input and output must keep their index (bit 2).
        public static let hasSighashSingle = Self(rawValue: 1 << 2)
    }
}

// MARK: Lock time

extension PartiallySignedTransaction {
    /// The transaction's lock time, determined as BIP370 says.
    ///
    /// Without inputs that require a lock time, it's ``fallbackLocktime``, or `0`. Otherwise it's the latest the
    /// inputs require of the kind they all allow: inputs without required lock times allow both, as do those with
    /// both, and when both kinds are allowed it's a block height.
    ///
    /// - Throws: `indeterminateLocktime` when some input requires only a time and another only a height.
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
    /// Adds an input after the others (BIP370's constructor), which keeps every `SIGHASH_SINGLE` signature's input
    /// and output at their index.
    ///
    /// - Throws: `requiresVersion2`; `inputsNotModifiable` unless ``modifiable`` has ``Modifiable/inputs``;
    ///   `invalidRequiredLocktime` or `indeterminateLocktime` for a required lock time out of its range or of a kind
    ///   other inputs don't allow; `locktimeChangesSignedInputs` when it would change the lock time of signed
    ///   inputs; `transactionIDMismatch` when its previous transaction isn't the one it spends from.
    public mutating func appendInput(_ input: Input) throws(PartiallySignedTransactionError) {
        try checkModifiable(.inputs)
        try Self.checkRequiredLocktimes(input)
        if let previousTransaction = input.previousTransaction, previousTransaction.id != input.outpoint.txID {
            throw .transactionIDMismatch
        }
        try checkLocktime(ins + [input])
        ins.append(input)
    }

    /// Adds an output after the others (BIP370's constructor).
    ///
    /// - Throws: `requiresVersion2`; `outputsNotModifiable` unless ``modifiable`` has ``Modifiable/outputs``.
    public mutating func appendOutput(_ output: Output) throws(PartiallySignedTransactionError) {
        try checkModifiable(.outputs)
        outs.append(output)
    }

    /// Removes input `i` (BIP370's constructor).
    ///
    /// - Throws: `requiresVersion2`; `inputsNotModifiable` unless ``modifiable`` has ``Modifiable/inputs``;
    ///   `sighashSinglePairChanged` when a later input may have a `SIGHASH_SINGLE` signature;
    ///   `locktimeChangesSignedInputs` when it would change the lock time of signed inputs.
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
    /// - Throws: `requiresVersion2`.
    /// - Precondition: `flags` has no flag but ``Modifiable/inputs`` and ``Modifiable/outputs``: signatures set
    ///   ``Modifiable/hasSighashSingle``.
    public mutating func disallowModifying(_ flags: Modifiable) throws(PartiallySignedTransactionError) {
        precondition(flags.isSubset(of: [.inputs, .outputs]), "Only inputs and outputs stop being modifiable")
        guard version == .v2 else { throw .requiresVersion2 }
        modifiable?.subtract(flags)
    }

    /// Removes output `i` (BIP370's constructor).
    ///
    /// - Throws: `requiresVersion2`; `outputsNotModifiable` unless ``modifiable`` has ``Modifiable/outputs``;
    ///   `sighashSinglePairChanged` when an input at `i` or later may have a `SIGHASH_SINGLE` signature.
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
    /// Converts the PSBT to `version`, with the same transaction and fields.
    ///
    /// A v0 PSBT becomes a v2 one that constructors can't change. A v2 PSBT becomes a v0 one with its unsigned
    /// transaction, which drops ``modifiable``, and makes every input's sequence explicit.
    ///
    /// - Throws: `requiredLocktimesInV0` when converting a v2 PSBT with inputs that require lock times, which v0
    ///   PSBTs can't have.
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

    /// This PSBT converted to `version`; see ``convert(to:)``.
    public func converted(to version: Version) throws(PartiallySignedTransactionError) -> PartiallySignedTransaction {
        var converted = self
        try converted.convert(to: version)
        return converted
    }
}
