import BitcoinBase
import BitcoinCrypto
import BitcoinMiniscript
import BitcoinPSBT
import BitcoinWallet
import Testing

/// The roles with v2 PSBTs (BIP370): the creator and constructors build the transaction from the PSBT's fields, and
/// signers say what constructors may still change.
struct PSBTv2RoleTests {
    typealias Kind = PSBTRoleTests.Kind

    /// A v2 PSBT that `count` constructors' inputs of `kind` for `key` went into, updated with what signers need.
    static func psbt(
        _ kind: Kind, _ key: PublicKey, count: Int = 1,
        modifiable: PartiallySignedTransaction.Modifiable? = [.inputs, .outputs]
    ) throws -> (PartiallySignedTransaction, [TransactionOutput]) {
        let (prevout, redeemScript) = PSBTRoleTests.prevout(kind, key)
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: Array(repeating: prevout, count: count))
        var psbt = try PartiallySignedTransaction(modifiable: [.inputs, .outputs])
        for i in 0..<count {
            try psbt.appendInput(
                .init(
                    outpoint: funding.outpoint(i), previousTransaction: kind == .p2pkh ? funding : nil,
                    witnessPreviousOutput: kind == .p2pkh ? nil : prevout, redeemScript: redeemScript))
        }
        try psbt.appendOutput(.init(value: 90_000, script: .payToWitnessPubkeyHash(key)))
        // What constructors may change from here on.
        psbt = try PartiallySignedTransaction(modifiable: modifiable, ins: psbt.ins, outs: psbt.outs)
        return (psbt, Array(repeating: prevout, count: count))
    }

    // MARK: Every role

    @Test("A v2 PSBT goes through every role, to the transaction of its v0 PSBT", arguments: Kind.allCases)
    func everyRole(_ kind: Kind) throws {
        let secretKey = SecretKey()
        var (psbt, prevouts) = try Self.psbt(kind, secretKey.publicKey, count: 2)
        var v0 = psbt
        try v0.convert(to: .v0)
        for i in psbt.ins.indices {
            try psbt.sign(input: i, using: secretKey)
            try v0.sign(input: i, using: secretKey)
        }
        psbt = try PartiallySignedTransaction(psbt.data)
        #expect(psbt.finalize().isEmpty)
        #expect(v0.finalize().isEmpty)
        let tx = try PartiallySignedTransaction(psbt.data).extractTransaction()
        try tx.verifyScripts(prevouts: prevouts)
        // Deterministic signatures of the same transaction.
        #expect(try v0.extractTransaction() == tx)
    }

    @Test("A required lock time is the transaction's, for a timelock to be satisfied (BIP370)")
    func requiredLocktimeSatisfiesTimelock() throws {
        let descriptor = try Descriptor(
            parsing: "wsh(and_v(v:pk(\(DescriptorPSBTTests.xprv(1))/0/*),after(100)))"
        ).derived(at: 0)
        let secretKey = try #require(descriptor.keys.first?.secretKey)
        let prevout = TransactionOutput(value: 100_000, script: try #require(descriptor.outputScript))
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [prevout])
        var psbt = try PartiallySignedTransaction(
            fallbackLocktime: .init(rawValue: 50),
            ins: [
                .init(
                    outpoint: funding.outpoint(0), sequence: .secondFinal, requiredHeightLocktime: .init(rawValue: 100),
                    witnessPreviousOutput: prevout)
            ],
            outs: [.init(value: 90_000, script: prevout.script)])
        try psbt.update(input: 0, with: descriptor)
        #expect(try psbt.locktime == .init(rawValue: 100)!)
        try psbt.sign(input: 0, using: secretKey)
        #expect(psbt.finalize().isEmpty)
        let tx = try psbt.extractTransaction()
        #expect(tx.locktime == .init(rawValue: 100)!)
        try tx.verifyScripts(prevouts: [prevout])
    }

    // MARK: Creator

    @Test("Inputs or outputs that may be added need a transaction of version 2 or more (BIP370)")
    func creatorTransactionVersion() throws {
        #expect(throws: PartiallySignedTransactionError.transactionVersionTooLow) {
            try PartiallySignedTransaction(transactionVersion: .v1, modifiable: [.inputs])
        }
        #expect(throws: PartiallySignedTransactionError.transactionVersionTooLow) {
            try PartiallySignedTransaction(transactionVersion: .v1, modifiable: [.outputs])
        }
        _ = try PartiallySignedTransaction(transactionVersion: .v1)
        _ = try PartiallySignedTransaction(transactionVersion: .v1, modifiable: [.hasSighashSingle])
        let created = try PartiallySignedTransaction()
        #expect(created.version == .v2)
        #expect(created.ins.isEmpty && created.outs.isEmpty)
        #expect(try PartiallySignedTransaction(created.data) == created)
    }

    @Test("Inputs whose required lock times no lock time satisfies, or are out of range (BIP370)")
    func creatorRequiredLocktimes() throws {
        #expect(throws: PartiallySignedTransactionError.indeterminateLocktime) {
            try PartiallySignedTransaction(ins: [
                .init(outpoint: .coinbase, requiredTimeLocktime: .init(rawValue: 500_000_000)),
                .init(outpoint: .coinbase, requiredHeightLocktime: .init(rawValue: 1)),
            ])
        }
        for input: PartiallySignedTransaction.Input in [
            .init(outpoint: .coinbase, requiredTimeLocktime: .init(rawValue: 499_999_999)),
            .init(outpoint: .coinbase, requiredHeightLocktime: .init(rawValue: 0)),
            .init(outpoint: .coinbase, requiredHeightLocktime: .init(rawValue: 500_000_000)),
        ] {
            #expect(throws: PartiallySignedTransactionError.invalidRequiredLocktime) {
                try PartiallySignedTransaction(ins: [input])
            }
        }
    }

    // MARK: Maps

    @Test("Updaters set the maps' fields, not the transaction's")
    func updaterKeepsTransaction() async throws {
        var (psbt, _) = try PSBTRoleTests.psbt(.p2wpkh, SecretKey().publicKey)
        psbt[input: 0].witnessScript = [.constant(1)]
        psbt[output: 0].redeemScript = [.constant(2)]
        #expect(psbt.ins[0].witnessScript == [.constant(1)])
        #expect(psbt.outs[0].redeemScript == [.constant(2)])
        psbt[input: 0] = .init(outpoint: psbt.ins[0].outpoint, sequence: psbt.ins[0].sequence)
        #expect(psbt.ins[0].witnessScript == nil)
        #if os(macOS) || os(Linux)
            await #expect(processExitsWith: .failure) {
                var (psbt, _) = try PSBTRoleTests.psbt(.p2wpkh, SecretKey().publicKey)
                psbt[input: 0] = .init(outpoint: .coinbase)
            }
            await #expect(processExitsWith: .failure) {
                var (psbt, _) = try PSBTRoleTests.psbt(.p2wpkh, SecretKey().publicKey)
                psbt[output: 0] = .init(value: 1, script: psbt.outs[0].script)
            }
        #endif
    }

    // MARK: Constructor

    @Test("Inputs and outputs are added and removed as the flags allow (BIP370)")
    func constructorFlags() throws {
        let key = SecretKey().publicKey
        let input = PartiallySignedTransaction.Input(outpoint: .coinbase)
        let output = PartiallySignedTransaction.Output(value: 1000, script: .payToWitnessPubkeyHash(key))
        var psbt = try PartiallySignedTransaction(modifiable: [.inputs, .outputs])
        try psbt.appendInput(input)
        try psbt.appendOutput(output)
        #expect(psbt.ins == [input] && psbt.outs == [output])
        #expect(try psbt.removeInput(at: 0) == input)
        #expect(try psbt.removeOutput(at: 0) == output)

        let cases:
            [(
                PartiallySignedTransaction.Modifiable?, PartiallySignedTransactionError?,
                PartiallySignedTransactionError?
            )] = [
                (nil, .inputsNotModifiable, .outputsNotModifiable),
                ([], .inputsNotModifiable, .outputsNotModifiable),
                ([.inputs], nil, .outputsNotModifiable),
                ([.outputs], .inputsNotModifiable, nil),
            ]
        for (flags, inputError, outputError) in cases {
            var psbt = try PartiallySignedTransaction(modifiable: flags)
            if let inputError {
                #expect(throws: inputError) { try psbt.appendInput(input) }
            } else {
                try psbt.appendInput(input)
            }
            if let outputError {
                #expect(throws: outputError) { try psbt.appendOutput(output) }
            } else {
                try psbt.appendOutput(output)
            }
        }

        var (v0, _) = try PSBTRoleTests.psbt(.p2wpkh, key)
        #expect(throws: PartiallySignedTransactionError.requiresVersion2) { try v0.appendInput(input) }
        #expect(throws: PartiallySignedTransactionError.requiresVersion2) { try v0.appendOutput(output) }
        #expect(throws: PartiallySignedTransactionError.requiresVersion2) { try v0.removeInput(at: 0) }
        #expect(throws: PartiallySignedTransactionError.requiresVersion2) { try v0.removeOutput(at: 0) }
        #expect(throws: PartiallySignedTransactionError.requiresVersion2) { try v0.disallowModifying(.inputs) }
    }

    @Test("Constructors done with inputs or outputs clear their flags (BIP370)")
    func constructorClearsFlags() async throws {
        let input = PartiallySignedTransaction.Input(outpoint: .coinbase)
        var psbt = try PartiallySignedTransaction(modifiable: [.inputs, .outputs, .hasSighashSingle])
        try psbt.appendInput(input)
        try psbt.disallowModifying(.inputs)
        #expect(psbt.modifiable == [.outputs, .hasSighashSingle])
        #expect(throws: PartiallySignedTransactionError.inputsNotModifiable) { try psbt.appendInput(input) }
        try psbt.disallowModifying([.inputs, .outputs])
        #expect(psbt.modifiable == [.hasSighashSingle])
        // The flags round-trip, and a PSBT without them stays without them.
        #expect(try PartiallySignedTransaction(psbt.data) == psbt)
        var unflagged = try PartiallySignedTransaction()
        try unflagged.disallowModifying(.outputs)
        #expect(unflagged.modifiable == nil)
        #if os(macOS) || os(Linux)
            await #expect(processExitsWith: .failure) {
                var psbt = try PartiallySignedTransaction(modifiable: [.hasSighashSingle])
                try psbt.disallowModifying(.hasSighashSingle)
            }
        #endif
    }

    @Test("An input whose required lock time isn't compatible isn't added (BIP370)")
    func constructorIncompatibleLocktime() throws {
        var psbt = try PartiallySignedTransaction(
            modifiable: [.inputs], ins: [.init(outpoint: .coinbase, requiredHeightLocktime: .init(rawValue: 100))])
        #expect(throws: PartiallySignedTransactionError.indeterminateLocktime) {
            try psbt.appendInput(.init(outpoint: .coinbase, requiredTimeLocktime: .init(rawValue: 600_000_000)))
        }
        #expect(throws: PartiallySignedTransactionError.invalidRequiredLocktime) {
            try psbt.appendInput(.init(outpoint: .coinbase, requiredHeightLocktime: .init(rawValue: 0)))
        }
        try psbt.appendInput(
            .init(
                outpoint: .coinbase, requiredTimeLocktime: .init(rawValue: 600_000_000),
                requiredHeightLocktime: .init(rawValue: 200)))
        #expect(psbt.ins.count == 2)
        #expect(try psbt.locktime == .init(rawValue: 200)!)
    }

    @Test("Inputs that would change the lock time of signed inputs aren't added or removed (BIP370)")
    func constructorLocktimeOfSignedInputs() throws {
        let secretKey = SecretKey()
        var (psbt, _) = try Self.psbt(.p2wpkh, secretKey.publicKey)
        psbt[input: 0].sighashType = .sighash(.allAnyCanPay)
        try psbt.sign(input: 0, using: secretKey, allowing: [.allAnyCanPay])
        #expect(psbt.modifiable == [.inputs])
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [.init(value: 1)])
        #expect(throws: PartiallySignedTransactionError.locktimeChangesSignedInputs) {
            try psbt.appendInput(.init(outpoint: funding.outpoint(0), requiredHeightLocktime: .init(rawValue: 100)))
        }
        try psbt.appendInput(.init(outpoint: funding.outpoint(0)))
        #expect(psbt.ins.count == 2)
        try psbt.removeInput(at: 1)

        // The lock time is the first input's: removing it would make it the fallback.
        var locked = try PartiallySignedTransaction(
            modifiable: [.inputs, .outputs],
            ins: [.init(outpoint: funding.outpoint(0), requiredHeightLocktime: .init(rawValue: 100))] + psbt.ins,
            outs: psbt.outs)
        #expect(throws: PartiallySignedTransactionError.locktimeChangesSignedInputs) { try locked.removeInput(at: 0) }
    }

    @Test("SIGHASH_SINGLE signatures keep their input and output (BIP370)")
    func constructorSighashSingle() throws {
        let secretKey = SecretKey()
        var (psbt, _) = try Self.psbt(.p2wpkh, secretKey.publicKey, count: 2)
        psbt[input: 0].sighashType = .sighash(.singleAnyCanPay)
        try psbt.sign(input: 0, using: secretKey, allowing: [.singleAnyCanPay])
        #expect(psbt.modifiable == [.inputs, .hasSighashSingle])
        // An input added after the others keeps the pair.
        try psbt.appendInput(.init(outpoint: .coinbase))
        try psbt.removeInput(at: 2)
        try psbt.removeInput(at: 1)
        try psbt.appendInput(psbt.ins[0])

        // With the second input's SIGHASH_SINGLE signature, as if outputs had stayed modifiable.
        let output = PartiallySignedTransaction.Output(value: 1, script: .empty)
        var (pair, _) = try Self.psbt(.p2wpkh, secretKey.publicKey, count: 2)
        try pair.appendOutput(output)
        pair[input: 1].sighashType = .sighash(.singleAnyCanPay)
        try pair.sign(input: 1, using: secretKey, allowing: [.singleAnyCanPay])
        var constructed = try PartiallySignedTransaction(
            modifiable: [.inputs, .outputs, .hasSighashSingle], ins: pair.ins, outs: pair.outs + [output])
        #expect(throws: PartiallySignedTransactionError.sighashSinglePairChanged) { try constructed.removeInput(at: 0) }
        #expect(throws: PartiallySignedTransactionError.sighashSinglePairChanged) {
            try constructed.removeOutput(at: 0)
        }
        #expect(throws: PartiallySignedTransactionError.sighashSinglePairChanged) {
            try constructed.removeOutput(at: 1)
        }
        try constructed.removeOutput(at: 2)
        try constructed.removeInput(at: 1)
        try constructed.removeOutput(at: 0)
    }

    // MARK: Signer

    /// What constructors may still change after a signature of each sighash type.
    static let signedModifiable: [(SighashType, PartiallySignedTransaction.Modifiable)] = [
        (.all, []), (.none, [.outputs]), (.single, [.hasSighashSingle]), (.allAnyCanPay, [.inputs]),
        (.noneAnyCanPay, [.inputs, .outputs]), (.singleAnyCanPay, [.inputs, .hasSighashSingle]),
    ]

    @Test("A signature updates what constructors may change (BIP370)", arguments: signedModifiable)
    func signerUpdatesModifiable(_ sighashType: SighashType, _ modifiable: PartiallySignedTransaction.Modifiable) throws
    {
        let secretKey = SecretKey()
        var (psbt, _) = try Self.psbt(.p2wpkh, secretKey.publicKey)
        psbt[input: 0].sighashType = .sighash(sighashType)
        // No signature, no change.
        try psbt.sign(input: 0, using: SecretKey(), allowing: [sighashType])
        #expect(psbt.modifiable == [.inputs, .outputs])
        try psbt.sign(input: 0, using: secretKey, allowing: [sighashType])
        #expect(psbt.modifiable == modifiable)
        #expect(try PartiallySignedTransaction(psbt.data).modifiable == modifiable)
    }

    @Test("A Schnorr signature with SIGHASH_DEFAULT signs as SIGHASH_ALL does (BIP370)")
    func signerTaprootDefault() throws {
        let descriptor = try Descriptor(parsing: "tr(\(DescriptorPSBTTests.xprv(1))/0/*)").derived(at: 0)
        let secretKey = try #require(descriptor.keys.first?.secretKey)
        let (v0, prevout) = try DescriptorPSBTTests.psbt(descriptor)
        var psbt = try PartiallySignedTransaction(
            transactionVersion: v0.transactionVersion, modifiable: [.inputs, .outputs, .init(rawValue: 0x80)],
            ins: v0.ins,
            outs: v0.outs)
        try psbt.sign(input: 0, using: secretKey)
        // Bits BIP370 doesn't define stay.
        #expect(psbt.modifiable == .init(rawValue: 0x80))
        #expect(psbt.finalize().isEmpty)
        try psbt.extractTransaction().verifyScripts(prevouts: [prevout])
    }

    @Test("Signers don't add flags to a PSBT without them") func signerWithoutModifiable() throws {
        let secretKey = SecretKey()
        var (psbt, _) = try Self.psbt(.p2wpkh, secretKey.publicKey, modifiable: nil)
        psbt[input: 0].sighashType = .sighash(.single)
        try psbt.sign(input: 0, using: secretKey, allowing: [.single])
        #expect(psbt.modifiable == nil)
    }

    // MARK: Updater

    @Test("Updaters set sequences of v2 PSBTs, which don't change their unique ID (BIP370)")
    func updaterSequence() throws {
        var (psbt, _) = try Self.psbt(.p2wpkh, SecretKey().publicKey)
        let (id, uniqueID) = (try psbt.unsignedTransaction.id, try psbt.uniqueID)
        try psbt.setSequence(.secondFinal, ofInput: 0)
        #expect(psbt.ins[0].sequence == .secondFinal)
        #expect(try psbt.unsignedTransaction.ins[0].sequence == .secondFinal)
        #expect(try psbt.unsignedTransaction.id != id)
        #expect(try psbt.uniqueID == uniqueID)
        #expect(try PartiallySignedTransaction(psbt.data) == psbt)

        var (v0, _) = try PSBTRoleTests.psbt(.p2wpkh, SecretKey().publicKey)
        #expect(throws: PartiallySignedTransactionError.requiresVersion2) {
            try v0.setSequence(.secondFinal, ofInput: 0)
        }
    }

    // MARK: Finalizer and extractor

    @Test("The finalizer keeps BIP370's fields, for the extractor (BIP370)")
    func finalizerKeepsFields() throws {
        let secretKey = SecretKey()
        var (psbt, prevouts) = try Self.psbt(.p2wpkh, secretKey.publicKey)
        try psbt.setSequence(.secondFinal, ofInput: 0)
        let unsignedTransaction = try psbt.unsignedTransaction
        try psbt.sign(input: 0, using: secretKey)
        #expect(psbt.finalize().isEmpty)
        let reparsed = try PartiallySignedTransaction(psbt.data)
        #expect(reparsed == psbt)
        #expect(reparsed.ins[0].outpoint == unsignedTransaction.ins[0].outpoint)
        #expect(reparsed.ins[0].sequence == .secondFinal)
        let tx = try reparsed.extractTransaction()
        #expect(tx.id == unsignedTransaction.id)
        try tx.verifyScripts(prevouts: prevouts)
    }

    // MARK: Combiner

    @Test("v2 PSBTs of the same unique ID combine, with what both let constructors do (BIP370)")
    func combine() throws {
        let secretKey = SecretKey()
        let (created, _) = try Self.psbt(.p2wpkh, secretKey.publicKey)
        var sequenced = created
        try sequenced.setSequence(.secondFinal, ofInput: 0)
        var signed = created
        signed[input: 0].sighashType = .sighash(.singleAnyCanPay)
        try signed.sign(input: 0, using: secretKey, allowing: [.singleAnyCanPay])
        for (first, second) in [(sequenced, signed), (signed, sequenced)] {
            var combined = first
            try combined.combine(with: second)
            #expect(combined.ins[0].sequence == .secondFinal)
            #expect(combined.ins[0].partialSignatures == signed.ins[0].partialSignatures)
            #expect(combined.modifiable == [.inputs, .hasSighashSingle])
        }
        // Without flags, nothing is modifiable.
        let (fixed, _) = try Self.psbt(.p2wpkh, secretKey.publicKey, modifiable: nil)
        var combined = created
        try combined.combine(with: fixed)
        #expect(combined.modifiable == [])
    }

    @Test("Combiners keep their own values of conflicting fields, or refuse them")
    func combineConflicts() throws {
        let key = SecretKey().publicKey
        var (psbt, _) = try Self.psbt(.p2wpkh, key)
        let xpub = DescriptorPSBTTests.master.neutered
        psbt.extendedPublicKeys[xpub] = DerivationPath(fingerprint: Fingerprint("00000001")!, indices: [])
        psbt[input: 0].redeemScript = [.constant(1)]
        try psbt.setSequence(Transaction.Input.Sequence(rawValue32: 0xffff_fffe), ofInput: 0)
        // The same values, and modifiable flags that differ, don't conflict.
        var same = psbt
        try same.disallowModifying(.inputs)
        try same.combine(with: psbt, onConflict: .reject)
        #expect(same.modifiable == [.outputs])

        let cases: [(PartiallySignedTransaction, PartiallySignedTransaction.Field)] = [
            (
                {
                    var other = psbt
                    other[input: 0].redeemScript = [.constant(2)]
                    return other
                }(),
                .input(.redeemScript)
            ),
            (
                {
                    var other = psbt
                    try! other.setSequence(.final, ofInput: 0)
                    return other
                }(),
                .input(.sequence)
            ),
            (
                {
                    var other = psbt
                    other.extendedPublicKeys[xpub] = DerivationPath(fingerprint: Fingerprint("00000002")!, indices: [])
                    return other
                }(),
                .global(.extendedPublicKey)
            ),
        ]
        for (other, field) in cases {
            #expect(throws: PartiallySignedTransactionError.combiningConflictingValues(field)) {
                try psbt.combined(with: other, onConflict: .reject)
            }
            #expect(try psbt.combined(with: other) == psbt)
        }
        // Outputs conflict too.
        var current = psbt
        current[output: 0].redeemScript = [.constant(1)]
        var other = psbt
        other[output: 0].redeemScript = [.constant(2)]
        #expect(throws: PartiallySignedTransactionError.combiningConflictingValues(.output(.redeemScript))) {
            try current.combined(with: other, onConflict: .reject)
        }
        #expect(try current.combined(with: other) == current)
    }

    @Test("PSBTs of different transactions or versions don't combine")
    func combineDifferent() throws {
        let key = SecretKey().publicKey
        var (psbt, _) = try Self.psbt(.p2wpkh, key)
        var other = psbt
        try other.appendOutput(.init(value: 1, script: .empty))
        #expect(throws: PartiallySignedTransactionError.combiningDifferentTransactions) {
            try psbt.combine(with: other)
        }
        var v0 = psbt
        try v0.convert(to: .v0)
        #expect(throws: PartiallySignedTransactionError.combiningDifferentTransactions) { try psbt.combine(with: v0) }
        // Another required lock time: another transaction.
        var locked = try PartiallySignedTransaction(
            modifiable: psbt.modifiable,
            ins: [
                .init(
                    outpoint: psbt.ins[0].outpoint, requiredHeightLocktime: .init(rawValue: 100),
                    witnessPreviousOutput: psbt.ins[0].witnessPreviousOutput)
            ], outs: psbt.outs)
        #expect(throws: PartiallySignedTransactionError.combiningDifferentTransactions) {
            try psbt.combine(with: locked)
        }
        #expect(throws: PartiallySignedTransactionError.combiningDifferentTransactions) {
            try locked.combine(with: psbt)
        }
    }

    // MARK: Conversion

    @Test("v0 and v2 PSBTs convert to each other (BIP370)", arguments: Kind.allCases)
    func conversion(_ kind: Kind) throws {
        let (v0, _) = try PSBTRoleTests.psbt(kind, SecretKey().publicKey, count: 2)
        var v2 = v0
        try v2.convert(to: .v2)
        #expect(v2.version == .v2)
        #expect(v2.modifiable == nil)
        #expect(try v2.unsignedTransaction == v0.unsignedTransaction)
        let reparsed = try PartiallySignedTransaction(v2.data)
        #expect(reparsed == v2)
        var back = reparsed
        try back.convert(to: .v0)
        #expect(back.data == v0.data)

        var locked = try PartiallySignedTransaction(ins: [
            .init(outpoint: .coinbase, requiredHeightLocktime: .init(rawValue: 1))
        ])
        #expect(throws: PartiallySignedTransactionError.requiredLocktimesInV0) { try locked.convert(to: .v0) }
        var unsequenced = try PartiallySignedTransaction(
            fallbackLocktime: .init(rawValue: 7), ins: [.init(outpoint: .coinbase)])
        try unsequenced.convert(to: .v0)
        #expect(try unsequenced.unsignedTransaction.ins[0].sequence == .final)
        #expect(try unsequenced.unsignedTransaction.locktime == .init(rawValue: 7)!)
        #expect(try PartiallySignedTransaction(unsequenced.data) == unsequenced)
    }
}
