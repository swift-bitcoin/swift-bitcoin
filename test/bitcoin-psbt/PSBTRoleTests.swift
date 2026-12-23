import BitcoinBase
import BitcoinCrypto
import BitcoinMiniscript
import BitcoinPSBT
import BitcoinWallet
import Testing

/// BIP174's roles with PSBTs they can't process: they throw, or (the signer) add nothing, and never trap.
struct PSBTRoleTests {
    enum Kind: CaseIterable { case p2pkh, p2wpkh, p2shP2wpkh }

    /// The output `key` can spend, and the redeem script it needs.
    static func prevout(_ kind: Kind, _ key: PublicKey) -> (TransactionOutput, Script?) {
        switch kind {
        case .p2pkh: (.init(value: 100_000, script: .payToPubkeyHash(key)), nil)
        case .p2wpkh: (.init(value: 100_000, script: .payToWitnessPubkeyHash(key)), nil)
        case .p2shP2wpkh:
            (
                .init(value: 100_000, script: .payToScriptHash(.payToWitnessPubkeyHash(key))),
                .payToWitnessPubkeyHash(key)
            )
        }
    }

    /// A PSBT spending `count` outputs of `kind` for `key`, updated with what signers need.
    static func psbt(_ kind: Kind, _ key: PublicKey, count: Int = 1) throws -> (
        PartiallySignedTransaction, [TransactionOutput]
    ) {
        let (prevout, redeemScript) = Self.prevout(kind, key)
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: Array(repeating: prevout, count: count))
        let tx = Transaction(
            version: .v2, ins: (0..<count).map { .init(outpoint: funding.outpoint($0)) },
            outs: [.init(value: 90_000, script: .payToWitnessPubkeyHash(key))])
        var psbt = try PartiallySignedTransaction(tx)
        for i in 0..<count {
            if kind == .p2pkh {
                psbt[input: i].previousTransaction = funding
            } else {
                psbt[input: i].witnessPreviousOutput = prevout
            }
            if let redeemScript { psbt[input: i].redeemScript = redeemScript }
        }
        return (psbt, Array(repeating: prevout, count: count))
    }

    // MARK: Signer

    @Test("Every input signs, not only the first", arguments: Kind.allCases)
    func signEveryInput(_ kind: Kind) throws {
        let secretKey = SecretKey()
        var (psbt, prevouts) = try Self.psbt(kind, secretKey.publicKey, count: 3)
        for i in psbt.ins.indices { try psbt.sign(input: i, using: secretKey) }
        #expect(psbt.ins.allSatisfy { $0.partialSignatures.count == 1 })
        #expect(psbt.finalize().isEmpty)
        #expect(try psbt.extractTransaction().verifyScripts(prevouts: prevouts))
    }

    @Test("A key that isn't the input's adds no signature (BIP174)", arguments: Kind.allCases)
    func foreignKey(_ kind: Kind) throws {
        var (psbt, _) = try Self.psbt(kind, SecretKey().publicKey)
        try psbt.sign(input: 0, using: SecretKey())
        #expect(psbt.ins[0].partialSignatures.isEmpty)
    }

    @Test("A key that isn't in the multisig adds no signature (BIP174)") func foreignMultisigKey() throws {
        let redeemScript = Script.payToMultisig(2, of: SecretKey().publicKey, SecretKey().publicKey)!
        let funding = Transaction(
            ins: [.init(outpoint: .coinbase)], outs: [.init(value: 100_000, script: .payToScriptHash(redeemScript))])
        let tx = Transaction(
            version: .v2, ins: [.init(outpoint: funding.outpoint(0))],
            outs: [.init(value: 90_000, script: redeemScript)])
        var psbt = try PartiallySignedTransaction(tx)
        psbt[input: 0].previousTransaction = funding
        psbt[input: 0].redeemScript = redeemScript
        try psbt.sign(input: 0, using: SecretKey())
        #expect(psbt.ins[0].partialSignatures.isEmpty)
    }

    @Test("Other inputs needn't be ready for an input to be signed (BIP174)", arguments: Kind.allCases)
    func otherInputsNotReady(_ kind: Kind) throws {
        let secretKey = SecretKey()
        var (psbt, _) = try Self.psbt(kind, secretKey.publicKey, count: 2)
        // Input 1 is someone else's, with no previous output yet: as in a coinjoin.
        let ready = psbt.ins[0]
        psbt = try PartiallySignedTransaction(psbt.unsignedTransaction)
        psbt[input: 0] = ready
        try psbt.sign(input: 0, using: secretKey)
        #expect(psbt.ins[0].partialSignatures.count == 1)
        #expect(throws: PartiallySignedTransactionError.missingPreviousOutput) { try psbt.checkForSigning() }
    }

    @Test("A previous transaction that isn't the one the input spends (BIP174)", arguments: Kind.allCases)
    func wrongPreviousTransaction(_ kind: Kind) throws {
        let secretKey = SecretKey()
        var (psbt, _) = try Self.psbt(kind, secretKey.publicKey)
        let (other, _) = try Self.psbt(kind, secretKey.publicKey)
        let otherFunding = Transaction(
            version: .v2, ins: [.init(outpoint: other.ins[0].outpoint)],
            outs: [Self.prevout(kind, secretKey.publicKey).0])
        psbt[input: 0].previousTransaction = otherFunding
        #expect(throws: PartiallySignedTransactionError.transactionIDMismatch) {
            try psbt.sign(input: 0, using: secretKey)
        }
        #expect(psbt.ins[0].partialSignatures.isEmpty)
    }

    @Test(
        "An ECDSA signer can't sign with SIGHASH_DEFAULT or an undefined sighash type (BIP174)",
        arguments: Kind.allCases)
    func unsupportedECDSASighashType(_ kind: Kind) throws {
        let secretKey = SecretKey()
        var (psbt, _) = try Self.psbt(kind, secretKey.publicKey)
        for sighashType: PartiallySignedTransaction.Input.SighashType in [.default, .unknown(4), .unknown(0x101)] {
            psbt[input: 0].sighashType = sighashType
            #expect(throws: PartiallySignedTransactionError.unsupportedSighashType) {
                try psbt.sign(input: 0, using: secretKey)
            }
            #expect(psbt.ins[0].partialSignatures.isEmpty)
        }
    }

    @Test("A signer signs only with the sighash types it allows (BIP174)", arguments: Kind.allCases)
    func allowedSighashTypes(_ kind: Kind) throws {
        let secretKey = SecretKey()
        var (psbt, _) = try Self.psbt(kind, secretKey.publicKey)
        psbt[input: 0].sighashType = .sighash(.none)
        // SIGHASH_ALL by default.
        #expect(throws: PartiallySignedTransactionError.sighashTypeNotAllowed) {
            try psbt.sign(input: 0, using: secretKey)
        }
        #expect(throws: PartiallySignedTransactionError.sighashTypeNotAllowed) {
            try psbt.sign(input: 0, using: secretKey, allowing: [.all, .noneAnyCanPay])
        }
        #expect(psbt.ins[0].partialSignatures.isEmpty)
        try psbt.sign(input: 0, using: secretKey, allowing: [.none])
        #expect(psbt.ins[0].partialSignatures.count == 1)
        // Without a sighash type, SIGHASH_ALL is to be allowed.
        psbt[input: 0].sighashType = nil
        psbt[input: 0].partialSignatures = [:]
        #expect(throws: PartiallySignedTransactionError.sighashTypeNotAllowed) {
            try psbt.sign(input: 0, using: secretKey, allowing: [.none])
        }
        try psbt.sign(input: 0, using: secretKey)
        #expect(psbt.ins[0].partialSignatures.count == 1)
    }

    @Test("A taproot signer signs with SIGHASH_DEFAULT, or the sighash type of the input (BIP371)")
    func taprootSighashTypes() throws {
        let descriptor = try Descriptor(parsing: "tr(\(DescriptorPSBTTests.xprv(1))/0/*)").derived(at: 0)
        let secretKey = try #require(descriptor.keys.first?.secretKey)
        for (sighashType, signatureSize) in [(SighashType?.none, 64), (.all, 65), (.singleAnyCanPay, 65)] {
            var (psbt, prevout) = try DescriptorPSBTTests.psbt(descriptor)
            psbt[input: 0].sighashType = sighashType.map { .sighash($0) } ?? .default
            try psbt.sign(input: 0, using: secretKey, allowing: [sighashType ?? .all])
            let signature = try #require(psbt.ins[0].tapKeySignature)
            #expect(signature.data.count == signatureSize)
            #expect(signature.sighashType == sighashType)
            #expect(psbt.finalize().isEmpty)
            try DescriptorPSBTTests.verify(psbt, prevout)
        }
    }

    @Test("An outpoint past the previous transaction's outputs") func outpointPastOutputs() throws {
        let secretKey = SecretKey()
        let funding = Transaction(
            ins: [.init(outpoint: .coinbase)], outs: [.init(value: 1000, script: .payToPubkeyHash(secretKey.publicKey))])
        let tx = Transaction(
            version: .v2, ins: [.init(outpoint: .init(tx: funding.id, out: 5)!)],
            outs: [.init(value: 900, script: .payToPubkeyHash(secretKey.publicKey))])
        var psbt = try PartiallySignedTransaction(tx)
        psbt[input: 0].previousTransaction = funding
        #expect(throws: PartiallySignedTransactionError.previousTransactionMissingOutput) {
            try psbt.sign(input: 0, using: secretKey)
        }
        // With a witness previous output too.
        psbt[input: 0].witnessPreviousOutput = TransactionOutput(
            value: 1000, script: .payToWitnessPubkeyHash(secretKey.publicKey))
        #expect(throws: PartiallySignedTransactionError.previousTransactionMissingOutput) {
            try psbt.sign(input: 0, using: secretKey)
        }
    }

    @Test("An input without its previous output") func missingPreviousOutput() throws {
        let secretKey = SecretKey()
        var (psbt, _) = try Self.psbt(.p2wpkh, secretKey.publicKey)
        psbt = try PartiallySignedTransaction(psbt.unsignedTransaction)
        #expect(throws: PartiallySignedTransactionError.missingPreviousOutput) {
            try psbt.sign(input: 0, using: secretKey)
        }
    }

    // MARK: Finalizer

    @Test("Signatures of another sighash type than the input's aren't finalized (BIP174)", arguments: Kind.allCases)
    func finalizeSighashTypeMismatch(_ kind: Kind) throws {
        let secretKey = SecretKey()
        var (psbt, prevouts) = try Self.psbt(kind, secretKey.publicKey)
        psbt[input: 0].sighashType = .sighash(.all)
        try psbt.sign(input: 0, using: secretKey)
        var mismatched = psbt
        mismatched[input: 0].sighashType = .sighash(.none)
        #expect(mismatched.finalize() == [0: .sighashTypeMismatch])
        #expect(mismatched.ins[0].finalScriptSig == nil && mismatched.ins[0].finalScriptWitness == nil)
        #expect(mismatched.ins[0].partialSignatures.count == 1)
        #expect(psbt.finalize().isEmpty)
        #expect(try psbt.extractTransaction().verifyScripts(prevouts: prevouts))
    }

    @Test("Taproot signatures of another sighash type than the input's aren't finalized (BIP174)")
    func finalizeTaprootSighashTypeMismatch() throws {
        let descriptor = try Descriptor(parsing: "tr(\(DescriptorPSBTTests.xprv(1))/0/*)").derived(at: 0)
        let secretKey = try #require(descriptor.keys.first?.secretKey)
        var (psbt, _) = try DescriptorPSBTTests.psbt(descriptor)
        try psbt.sign(input: 0, using: secretKey) // SIGHASH_DEFAULT
        psbt[input: 0].sighashType = .sighash(.all)
        #expect(psbt.finalize() == [0: .sighashTypeMismatch])
        #expect(psbt.ins[0].tapKeySignature != nil)
    }

    @Test("The finalizer keeps the previous output, and proprietary and unknown fields (BIP174)")
    func finalizeKeepsFields() throws {
        let secretKey = SecretKey()
        let (updated, _) = try Self.psbt(.p2wpkh, secretKey.publicKey)
        let proprietary: [PartiallySignedTransaction.ProprietaryKey: [UInt8]] = [
            .init(identifier: [0x61], subtype: 1, data: [0x02]): [0x03]
        ]
        // An unknown input type, 0x30, before the input map's end (the output map is empty).
        var created = try PartiallySignedTransaction(updated.unsignedTransaction)
        created[input: 0].witnessPreviousOutput = updated.ins[0].witnessPreviousOutput
        created[input: 0].proprietaryFields = proprietary
        let data = Array(created.data.dropLast(2)) + [0x02, 0x30, 0x01, 0x01, 0x42, 0x00, 0x00]
        var psbt = try PartiallySignedTransaction(data)
        try psbt.sign(input: 0, using: secretKey)
        #expect(psbt.finalize().isEmpty)
        #expect(psbt.ins[0].witnessPreviousOutput == updated.ins[0].witnessPreviousOutput)
        #expect(psbt.ins[0].proprietaryFields == proprietary)
        #expect(psbt.data.firstRange(of: [0x02, 0x30, 0x01, 0x01, 0x42]) != nil)
        let reparsed = try PartiallySignedTransaction(psbt.data)
        #expect(reparsed == psbt)
    }

    // MARK: Extractor

    @Test("No transaction while an input isn't finalized (BIP174)") func extractUnfinalized() throws {
        let secretKey = SecretKey()
        var (psbt, _) = try Self.psbt(.p2wpkh, secretKey.publicKey, count: 2)
        #expect(throws: PartiallySignedTransactionError.unfinalizedInput(0)) { try psbt.extractTransaction() }
        try psbt.sign(input: 0, using: secretKey)
        #expect(psbt.finalize() == [1: .satisfaction(.unavailable)])
        #expect(throws: PartiallySignedTransactionError.unfinalizedInput(1)) { try psbt.extractTransaction() }
    }

    // MARK: Creator

    @Test("A signed transaction") func signedTransaction() throws {
        var tx = Transaction(
            version: .v2, ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 1000, script: .payToWitnessPubkeyHash(SecretKey().publicKey))])
        tx.ins[0].script = [.constant(1)]
        #expect(throws: PartiallySignedTransactionError.unsignedTransactionHasScriptSig) {
            try PartiallySignedTransaction(tx)
        }
        tx.ins[0].script = .empty
        tx.ins[0].witness = .init([[0x01]])
        #expect(throws: PartiallySignedTransactionError.unsignedTransactionHasWitness) {
            try PartiallySignedTransaction(tx)
        }
    }

    // MARK: Combiner

    @Test("Every field of either PSBT, in either order (BIP174)", arguments: Kind.allCases)
    func combineKeepsEveryField(_ kind: Kind) throws {
        let secretKey = SecretKey()
        let (updated, _) = try Self.psbt(kind, secretKey.publicKey)
        let created = try PartiallySignedTransaction(updated.unsignedTransaction)
        var signed = updated
        try signed.sign(input: 0, using: secretKey)
        for (first, second) in [(created, signed), (signed, created)] {
            var combined = first
            try combined.combine(with: second)
            #expect(combined == signed)
        }
    }

    @Test("PSBTs of different transactions") func combineDifferentTransactions() throws {
        var (psbt, _) = try Self.psbt(.p2wpkh, SecretKey().publicKey)
        let (other, _) = try Self.psbt(.p2wpkh, SecretKey().publicKey)
        #expect(throws: PartiallySignedTransactionError.combiningDifferentTransactions) {
            try psbt.combine(with: other)
        }
    }
}
