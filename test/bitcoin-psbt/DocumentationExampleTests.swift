import BitcoinBase
import BitcoinCrypto
import BitcoinMiniscript
import BitcoinPSBT
import BitcoinWallet
import Testing

/// The examples of the BitcoinPSBT documentation catalog, which these tests keep compiling and working. Keep each
/// test in step with the article it names.
struct DocumentationExampleTests {
    // MARK: GettingStarted.md

    @Test("Getting Started: a payment from a watch-only wallet, signed elsewhere")
    func gettingStarted() throws {
        // The signer holds the key; the wallet knows only its address, and the transaction that paid it.
        let secretKey = SecretKey()
        let address = SegwitAddress(secretKey.publicKey)
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [address.out(100_000)])
        let recipient = SegwitAddress(SecretKey().publicKey)
        let change = SegwitAddress(SecretKey().publicKey)

        // Creator.
        let unsigned = Transaction(
            version: .v2,
            ins: [.init(outpoint: funding.outpoint(0))],
            outs: [recipient.out(60_000), change.out(39_000)])
        var psbt = try PartiallySignedTransaction(unsigned)

        // Updater.
        psbt[input: 0].witnessPreviousOutput = funding.outs[0]
        let request = psbt.base64

        // Signer.
        var received = try PartiallySignedTransaction(base64: request)
        let fee = try received.fee // 1,000 satoshis
        #expect(fee == 1_000)
        try received.sign(input: 0, using: secretKey)
        let response = received.base64

        // Input finalizer and transaction extractor.
        var signed = try PartiallySignedTransaction(base64: response)
        let failures = signed.finalize()
        #expect(failures.isEmpty)
        let transaction = try signed.extractTransaction()
        try transaction.verifyScripts(prevouts: [funding.outs[0]])
    }

    @Test("Getting Started: handling errors")
    func gettingStartedErrors() throws {
        let text = "cHNidP8=" // The magic bytes alone, without a global map.
        var message = ""
        func print(_ text: String) { message = text }
        do {
            let psbt = try PartiallySignedTransaction(base64: text)
            print("\(psbt.ins.count) inputs")
        } catch .invalidBase64 {
            print("That isn't base64.")
        } catch .invalidValue(let field) {
            print("The field \(field) isn't valid.")
        } catch {
            print("That isn't a PSBT: \(error).")
        }
        #expect(message == "That isn't a PSBT: the global map is missing or malformed.")
    }

    // MARK: MultipleSigners.md

    @Test("Multiple signers: a 2-of-2 multisig, signed separately and combined")
    func multipleSigners() throws {
        let alice = SecretKey()
        let bob = SecretKey()
        let witnessScript = Script.payToMultisig(2, of: alice.publicKey, bob.publicKey)!
        let funding = Transaction(
            ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 100_000, script: .payToWitnessScriptHash(witnessScript))])
        let unsigned = Transaction(
            version: .v2,
            ins: [.init(outpoint: funding.outpoint(0))],
            outs: [.init(value: 99_000, script: .payToWitnessPubkeyHash(SecretKey().publicKey))])

        // The coordinator creates and updates the PSBT.
        var psbt = try PartiallySignedTransaction(unsigned)
        psbt[input: 0].witnessPreviousOutput = funding.outs[0]
        psbt[input: 0].witnessScript = witnessScript
        let aliceMaster = Fingerprint("d34db33f")! // The fingerprints of their master keys.
        let bobMaster = Fingerprint("b0b0b0b0")!
        psbt[input: 0].derivationPaths[alice.publicKey] = DerivationPath(fingerprint: aliceMaster, indices: [0, 7])
        psbt[input: 0].derivationPaths[bob.publicKey] = DerivationPath(fingerprint: bobMaster, indices: [0, 3])

        // Each signer signs its own copy.
        var signedByAlice = psbt
        try signedByAlice.sign(input: 0, using: alice)
        var signedByBob = psbt
        try signedByBob.sign(input: 0, using: bob)

        // The combiner collects the signatures, and the finalizer builds the witness.
        var combined = try signedByAlice.combined(with: signedByBob)
        #expect(combined.ins[0].partialSignatures.count == 2)
        #expect(combined.finalize().isEmpty)
        let transaction = try combined.extractTransaction()
        try transaction.verifyScripts(prevouts: [funding.outs[0]])

        // Conflicts.
        var resigned = psbt
        resigned[input: 0].sighashType = .sighash(.allAnyCanPay)
        try resigned.sign(input: 0, using: alice, allowing: [.all, .allAnyCanPay])
        var outcome = ""
        func print(_ text: String) { outcome = text }
        do {
            try signedByAlice.combine(with: resigned, onConflict: .reject)
        } catch .combiningConflictingValues(.input(.partialSignature)) {
            print("Two different signatures for one key.")
        } catch .combiningConflictingValues {
            print("Both PSBTs have a field with different values.")
        } catch {
            print("The PSBTs don't combine: \(error).")
        }
        #expect(outcome == "Two different signatures for one key.")
    }

    // MARK: ConstructingTogether.md

    @Test("Constructing together: inputs and outputs from two parties")
    func constructingTogether() throws {
        let alice = SecretKey()
        let bob = SecretKey()
        let alicesFunding = Transaction(
            ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 50_000, script: .payToWitnessPubkeyHash(alice.publicKey))])
        let bobsFunding = Transaction(
            ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 70_000, script: .payToWitnessPubkeyHash(bob.publicKey))]
        )

        // The creator lets constructors add inputs and outputs.
        var psbt = try PartiallySignedTransaction(modifiable: [.inputs, .outputs])

        // Alice adds her input and output, and then Bob his.
        try psbt.appendInput(.init(outpoint: alicesFunding.outpoint(0), witnessPreviousOutput: alicesFunding.outs[0]))
        try psbt.appendOutput(.init(value: 49_000, script: .payToWitnessPubkeyHash(SecretKey().publicKey)))
        try psbt.appendInput(.init(outpoint: bobsFunding.outpoint(0), witnessPreviousOutput: bobsFunding.outs[0]))
        try psbt.appendOutput(.init(value: 69_000, script: .payToWitnessPubkeyHash(SecretKey().publicKey)))

        // Done: no more inputs or outputs.
        try psbt.disallowModifying([.inputs, .outputs])
        #expect(psbt.modifiable == [])

        try psbt.sign(input: 0, using: alice)
        try psbt.sign(input: 1, using: bob)
        #expect(psbt.finalize().isEmpty)
        let transaction = try psbt.extractTransaction()
        try transaction.verifyScripts(prevouts: [alicesFunding.outs[0], bobsFunding.outs[0]])
    }

    @Test("Constructing together: an offer signed before it's complete")
    func constructingOffer() throws {
        let alice = SecretKey()
        let bob = SecretKey()
        let alicesFunding = Transaction(
            ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 50_000, script: .payToWitnessPubkeyHash(alice.publicKey))])
        let bobsFunding = Transaction(
            ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 10_500, script: .payToWitnessPubkeyHash(bob.publicKey))]
        )

        // Alice spends 50,000 satoshis to be paid 60,000: she signs her input with only the output it pays.
        var offer = try PartiallySignedTransaction(modifiable: [.inputs, .outputs])
        try offer.appendInput(.init(outpoint: alicesFunding.outpoint(0), witnessPreviousOutput: alicesFunding.outs[0]))
        try offer.appendOutput(.init(value: 60_000, script: .payToWitnessPubkeyHash(alice.publicKey)))
        offer[input: 0].sighashType = .sighash(.singleAnyCanPay)
        try offer.sign(input: 0, using: alice, allowing: [.singleAnyCanPay])
        // Inputs may still be added, but no outputs.
        #expect(offer.modifiable == [.inputs, .hasSighashSingle])

        // Bob takes the offer: he adds an input that pays the difference and the fee, and signs everything.
        try offer.appendInput(.init(outpoint: bobsFunding.outpoint(0), witnessPreviousOutput: bobsFunding.outs[0]))
        try offer.sign(input: 1, using: bob)
        #expect(offer.modifiable == [.hasSighashSingle])

        #expect(offer.finalize().isEmpty)
        let transaction = try offer.extractTransaction()
        try transaction.verifyScripts(prevouts: [alicesFunding.outs[0], bobsFunding.outs[0]])
    }

    @Test("Constructing together: sequences, unique IDs and versions")
    func constructingVersions() throws {
        let key = SecretKey()
        let funding = Transaction(
            ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 50_000, script: .payToWitnessPubkeyHash(key.publicKey))]
        )
        var psbt = try PartiallySignedTransaction(
            fallbackLocktime: .disabled,
            ins: [.init(outpoint: funding.outpoint(0), witnessPreviousOutput: funding.outs[0])],
            outs: [.init(value: 49_000, script: .payToWitnessPubkeyHash(key.publicKey))])
        let id = try psbt.uniqueID
        try psbt.setSequence(Transaction.Input.Sequence(rawValue32: 0xffff_fffd), ofInput: 0)
        #expect(try psbt.uniqueID == id)

        // A wallet that only reads version 0 PSBTs.
        let v0 = try psbt.converted(to: .v0)
        #expect(v0.version == .v0)
        #expect(try v0.unsignedTransaction == psbt.unsignedTransaction)
    }

    // MARK: Descriptors.md

    @Test("Descriptors: a taproot input, updated from its descriptor")
    func descriptorsTaproot() throws {
        let master = try ExtendedKey(seed: [UInt8](repeating: 7, count: 32))
        let account = try master.derived(at: 86, hardened: true)
        let descriptor = try Descriptor(parsing: "tr(\(account.neutered.serialized)/0/*)").derived(at: 0)
        let previousOutput = TransactionOutput(value: 100_000, script: descriptor.outputScript!)
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [previousOutput])

        let unsigned = Transaction(
            version: .v2,
            ins: [.init(outpoint: funding.outpoint(0))],
            outs: [.init(value: 99_000, script: previousOutput.script)])
        var psbt = try PartiallySignedTransaction(unsigned)
        psbt[input: 0].witnessPreviousOutput = previousOutput
        try psbt.update(input: 0, with: descriptor)
        #expect(psbt.ins[0].tapInternalKey != nil)

        try psbt.sign(using: account)
        #expect(psbt.finalize().isEmpty)
        let transaction = try psbt.extractTransaction()
        try transaction.verifyScripts(prevouts: [previousOutput])
    }

    @Test("Descriptors: a Miniscript input, with a timelock")
    func descriptorsMiniscript() throws {
        let master = try ExtendedKey(seed: [UInt8](repeating: 7, count: 32))
        let alice = try master.derived(at: 1, hardened: true)
        let bob = try master.derived(at: 2, hardened: true)
        // Alice and Bob together, or Alice alone after 144 blocks.
        let (aliceXpub, bobXpub) = (alice.neutered.serialized, bob.neutered.serialized)
        let descriptor = try Descriptor(
            parsing: "wsh(and_v(v:pk(\(aliceXpub)/0/*),or_d(pk(\(bobXpub)/0/*),older(144))))"
        ).derived(at: 4)
        let previousOutput = TransactionOutput(value: 100_000, script: descriptor.outputScript!)
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [previousOutput])
        let unsigned = Transaction(
            version: .v2,
            ins: [.init(outpoint: funding.outpoint(0), sequence: .init(rawValue32: 0xffff_fffe))],
            outs: [.init(value: 99_000, script: previousOutput.script)])

        var psbt = try PartiallySignedTransaction(unsigned)
        psbt[input: 0].witnessPreviousOutput = previousOutput
        try psbt.update(input: 0, with: descriptor)

        try psbt.sign(using: alice)
        // Bob hasn't signed, and 144 blocks haven't passed.
        #expect(psbt.finalize() == [0: .satisfaction(.unavailable)])

        try psbt.sign(using: bob)
        #expect(psbt.finalize().isEmpty)
        let transaction = try psbt.extractTransaction()
        try transaction.verifyScripts(prevouts: [previousOutput])
    }

    @Test("Descriptors: describing change")
    func descriptorsChange() throws {
        let master = try ExtendedKey(seed: [UInt8](repeating: 7, count: 32))
        let account = try master.derived(at: 84, hardened: true).neutered.serialized
        let change = try Descriptor(parsing: "wpkh(\(account)/1/*)").derived(at: 12)
        let unsigned = Transaction(
            version: .v2,
            ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 10_000, script: try #require(change.outputScript))])
        var psbt = try PartiallySignedTransaction(unsigned)
        try psbt.update(output: 0, with: change)
        #expect(psbt.outs[0].derivationPaths.values.map(\.indices) == [[1, 12]])
    }
}
