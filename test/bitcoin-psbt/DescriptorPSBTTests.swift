import BitcoinBase
import BitcoinCrypto
import BitcoinMiniscript
import BitcoinPSBT
import BitcoinWallet
import Testing

/// The PSBT roles with descriptors: the updater fills inputs in from a descriptor, signers sign, and the Miniscript
/// finalizer builds witnesses that the script interpreter accepts.
struct DescriptorPSBTTests {
    static let master = try! ExtendedKey(seed: [UInt8](repeating: 3, count: 32))
    static func xprv(_ account: Int) -> String { master.derive(child: account, harden: true).serialized }

    /// A PSBT spending an output of `descriptor`, updated from it.
    static func psbt(_ descriptor: Descriptor, sequence: Int = 0xffff_fffe, legacy: Bool = false) throws -> (
        PartiallySignedTransaction, TransactionOutput
    ) {
        let prevout = TransactionOutput(value: 100_000, script: try #require(descriptor.outputScript))
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [prevout])
        let tx = Transaction(
            version: .v2, ins: [.init(outpoint: funding.outpoint(0), sequence: .init(sequence))],
            outs: [.init(value: 90_000, script: prevout.script)])
        var psbt = try PartiallySignedTransaction(tx)
        if legacy {
            psbt[input: 0].previousTransaction = funding
        } else {
            psbt[input: 0].witnessPreviousOutput = prevout
        }
        try psbt.update(input: 0, with: descriptor)
        return (psbt, prevout)
    }

    static func verify(_ psbt: PartiallySignedTransaction, _ prevout: TransactionOutput) throws {
        #expect(try psbt.extractTransaction().verifyScripts(prevouts: [prevout]))
    }

    @Test func wsh() throws {
        let descriptor = try Descriptor(
            parsing: "wsh(and_v(v:pk(\(Self.xprv(1))/0/*),or_d(pk(\(Self.xprv(2))/0/*),older(144))))"
        ).derived(at: 4)
        let secrets = descriptor.keys.compactMap(\.secretKey)
        var (psbt, prevout) = try Self.psbt(descriptor)
        guard case .wsh(let template) = descriptor else {
            Issue.record()
            return
        }
        #expect(psbt.ins[0].witnessScript == Script(try #require(template.miniscript).evaluated))
        // Without an origin, the derivation starts at the extended key: `/0/4`.
        #expect(psbt.ins[0].derivationPaths.values.map(\.indices) == [[0, 4], [0, 4]])

        try psbt.sign(input: 0, using: secrets[0])
        // Key 2 or 144 blocks are still missing.
        #expect(psbt.finalize() == [0: .satisfaction(.unavailable)])
        #expect(try PartiallySignedTransaction(psbt.data) == psbt)
        try psbt.sign(input: 0, using: secrets[1])
        #expect(psbt.finalize().isEmpty)
        #expect(psbt.ins[0].partialSignatures.isEmpty && psbt.ins[0].witnessScript == nil)
        try Self.verify(psbt, prevout)

        // After 144 blocks, the first key is enough.
        var (timelocked, timelockedPrevout) = try Self.psbt(descriptor, sequence: 144)
        try timelocked.sign(input: 0, using: secrets[0])
        #expect(timelocked.finalize().isEmpty)
        try Self.verify(timelocked, timelockedPrevout)
    }

    @Test func taproot() throws {
        let descriptor = try Descriptor(
            parsing:
                "tr(\(Self.xprv(1))/0/*,{pk(\(Self.xprv(2))/0/*),and_v(v:pk(\(Self.xprv(3))/0/*),older(10))})"
        ).derived(at: 1)
        let secrets = descriptor.keys.compactMap(\.secretKey)
        var (psbt, prevout) = try Self.psbt(descriptor)
        #expect(psbt.ins[0].tapInternalKey == descriptor.tapInternalKey)
        #expect(psbt.ins[0].tapMerkleRoot?.data == descriptor.tapMerkleRoot)
        #expect(psbt.ins[0].tapLeafScripts.count == 2)
        // Each leaf of a tree of two is one node away from the root: the other leaf.
        let leafHashes = psbt.ins[0].tapLeafScripts.values.map {
            PartiallySignedTransaction.TapLeafHash(script: $0.script)
        }
        for (controlBlock, leaf) in psbt.ins[0].tapLeafScripts {
            #expect(controlBlock.internalKey == descriptor.tapInternalKey)
            #expect(controlBlock.leafVersion == leaf.leafVersion)
            #expect(PartiallySignedTransaction.ControlBlock(controlBlock.data) == controlBlock)
            let other = try #require(leafHashes.first { $0 != .init(script: leaf.script) })
            #expect(controlBlock.path == [.init(other)])
        }
        // The internal key is in no leaf; each leaf key is in one.
        #expect(psbt.ins[0].tapDerivationPaths.values.map(\.leafHashes.count).sorted() == [0, 1, 1])
        #expect(Set(psbt.ins[0].tapDerivationPaths.values.flatMap(\.leafHashes)) == Set(leafHashes))

        // The script path, with the first leaf's key.
        try psbt.sign(input: 0, using: secrets[1])
        #expect(psbt.ins[0].tapKeySignature == nil && psbt.ins[0].tapScriptSignatures.count == 1)
        #expect(psbt.ins[0].tapScriptSignatures.keys.allSatisfy { leafHashes.contains($0.leafHash) })
        #expect(try PartiallySignedTransaction(psbt.data) == psbt)
        #expect(psbt.finalize().isEmpty)
        #expect(psbt.ins[0].finalScriptWitness?.stack.count == 3)
        #expect(psbt.ins[0].tapLeafScripts.isEmpty)
        try Self.verify(psbt, prevout)

        // The key path.
        var (keyPath, keyPathPrevout) = try Self.psbt(descriptor)
        try keyPath.sign(input: 0, using: secrets[0])
        #expect(keyPath.ins[0].tapKeySignature != nil && keyPath.ins[0].tapScriptSignatures.isEmpty)
        #expect(keyPath.finalize().isEmpty)
        #expect(keyPath.ins[0].finalScriptWitness?.stack.count == 1)
        try Self.verify(keyPath, keyPathPrevout)

        // The second leaf needs 10 blocks.
        var (early, _) = try Self.psbt(descriptor)
        try early.sign(input: 0, using: secrets[2])
        #expect(early.finalize() == [0: .satisfaction(.unavailable)])
        var (late, latePrevout) = try Self.psbt(descriptor, sequence: 10)
        try late.sign(input: 0, using: secrets[2])
        #expect(late.finalize().isEmpty)
        try Self.verify(late, latePrevout)
    }

    @Test func singleKeys() throws {
        for (text, legacy) in [("wpkh(\(Self.xprv(1))/0/*)", false), ("pkh(\(Self.xprv(2))/0/*)", true)] {
            let descriptor = try Descriptor(parsing: text).derived(at: 2)
            var (psbt, prevout) = try Self.psbt(descriptor, legacy: legacy)
            #expect(psbt.ins[0].derivationPaths.count == 1)
            try psbt.sign(input: 0, using: try #require(descriptor.keys[0].secretKey))
            #expect(psbt.finalize().isEmpty, "\(text)")
            try Self.verify(psbt, prevout)
        }
    }

    @Test func outputs() throws {
        let tr = try Descriptor(
            parsing:
                "tr(\(Self.xprv(1))/1/*,{pk(\(Self.xprv(2))/1/*),{pk(\(Self.xprv(3))/1/*),pk(\(Self.xprv(4))/1/*)}})")
        let change = tr.derived(at: 0)
        let wsh = try Descriptor(parsing: "wsh(pk(\(Self.xprv(5))/1/*))").derived(at: 0)
        let tx = Transaction(
            version: .v2, ins: [.init(outpoint: .coinbase)],
            outs: [
                .init(value: 1, script: try #require(change.outputScript)),
                .init(value: 1, script: try #require(wsh.outputScript)),
            ])
        var psbt = try PartiallySignedTransaction(tx)
        try psbt.update(output: 0, with: change)
        try psbt.update(output: 1, with: wsh)
        #expect(psbt.outs[0].tapInternalKey == change.tapInternalKey)
        #expect(psbt.outs[0].tapTree?.map(\.depth) == [1, 2, 2])
        #expect(psbt.outs[0].tapDerivationPaths.count == 4)
        #expect(psbt.outs[1].witnessScript != nil && psbt.outs[1].derivationPaths.count == 1)
        #expect(try PartiallySignedTransaction(psbt.data) == psbt)

        #expect(throws: PartiallySignedTransactionError.descriptorNotDefinite) { try psbt.update(output: 0, with: tr) }
        #expect(throws: PartiallySignedTransactionError.descriptorMismatch) { try psbt.update(output: 0, with: wsh) }
        psbt[input: 0].witnessPreviousOutput = TransactionOutput(value: 1, script: try #require(change.outputScript))
        #expect(throws: PartiallySignedTransactionError.descriptorMismatch) { try psbt.update(input: 0, with: wsh) }
    }

    @Test func finalizationErrors() throws {
        let descriptor = try Descriptor(parsing: "wsh(pk(\(Self.xprv(1))/0/*))").derived(at: 0)
        let tx = Transaction(version: .v2, ins: [.init(outpoint: .coinbase)], outs: [])
        var unknown = try PartiallySignedTransaction(tx)
        #expect(unknown.finalize() == [0: .missingPreviousOutput])
        unknown[input: 0].witnessPreviousOutput = TransactionOutput(
            value: 1, script: try #require(descriptor.outputScript))
        #expect(unknown.finalize() == [0: .missingScript])
        unknown[input: 0].witnessScript = [.constant(1)]
        #expect(unknown.finalize() == [0: .wrongScript])
        // Not a standard output script.
        var other = try PartiallySignedTransaction(tx)
        other[input: 0].witnessPreviousOutput = TransactionOutput(value: 1, script: [.constant(1)])
        #expect(other.finalize() == [0: .unsupportedScript])
    }

    /// Malformed BIP371 fields, as its invalid test vectors describe them.
    @Test func invalidTaprootFields() throws {
        let tx = Transaction(version: .v2, ins: [.init(outpoint: .coinbase)], outs: [.init(value: 1, script: [])])
        let empty = try PartiallySignedTransaction(tx).data
        func entry(_ type: UInt8, _ key: [UInt8], _ value: [UInt8]) -> [UInt8] {
            Self.compactSize(key.count + 1) + [type] + key + Self.compactSize(value.count) + value
        }
        // The last two bytes end the input and output maps.
        func input(_ entry: [UInt8]) -> [UInt8] { Array(empty.prefix(empty.count - 2)) + entry + [0, 0] }
        func output(_ entry: [UInt8]) -> [UInt8] { Array(empty.prefix(empty.count - 1)) + entry + [0] }
        let key = [UInt8](SecretKey().taprootInternalKey.xOnlyData)
        let compressed = SecretKey().pubkey.data
        let signature = [UInt8](repeating: 1, count: 64)
        let hash = [UInt8](repeating: 2, count: 32)
        let notAKey = [UInt8](repeating: 0xff, count: 32)
        let derivation = [0] + [UInt8](repeating: 0, count: 4)
        for (data, error) in [
            (input(entry(0x17, [], compressed)), PartiallySignedTransactionError.invalidValue(.input(.tapInternalKey))),
            (input(entry(0x13, [], Array(signature.dropLast()))), .invalidValue(.input(.tapKeySignature))),
            (input(entry(0x13, [], signature + [1, 1])), .invalidValue(.input(.tapKeySignature))),
            // A sighash byte that isn't a sighash type.
            (input(entry(0x13, [], signature + [0x04])), .invalidValue(.input(.tapKeySignature))),
            (input(entry(0x14, key + hash, signature + [0])), .invalidValue(.input(.tapScriptSignature))),
            (input(entry(0x16, compressed, derivation)), .invalidKey(.input(.tapDerivationPath))),
            (output(entry(0x05, [], compressed)), .invalidValue(.output(.tapInternalKey))),
            (output(entry(0x07, compressed, derivation)), .invalidKey(.output(.tapDerivationPath))),
            (input(entry(0x14, compressed + hash, signature)), .invalidKey(.input(.tapScriptSignature))),
            (input(entry(0x14, key + hash, signature + [1, 1])), .invalidValue(.input(.tapScriptSignature))),
            (input(entry(0x14, key + hash, Array(signature.dropLast()))), .invalidValue(.input(.tapScriptSignature))),
            (
                input(entry(0x15, [0xc0] + key + [UInt8](repeating: 0, count: 32 * 129), [0x51, 0xc0])),
                .invalidKey(.input(.tapLeafScript))
            ),
            (input(entry(0x15, [0xc0] + key.dropLast(), [0x51, 0xc0])), .invalidKey(.input(.tapLeafScript))),
            // An internal key that isn't on the curve.
            (input(entry(0x15, [0xc0] + notAKey, [0x51, 0xc0])), .invalidKey(.input(.tapLeafScript))),
            (input(entry(0x17, [], notAKey)), .invalidValue(.input(.tapInternalKey))),
            (output(entry(0x05, [], notAKey)), .invalidValue(.output(.tapInternalKey))),
            (input(entry(0x15, [0xc0] + key, [0x51, 0xc2])), .invalidValue(.input(.tapLeafScript))),
        ] {
            #expect(throws: error) { try PartiallySignedTransaction(data) }
        }
        // The same fields, well formed.
        let valid = input(
            entry(0x17, [], key) + entry(0x13, [], signature) + entry(0x14, key + hash, signature + [0x81])
                + entry(0x15, [0xc0] + key, [0x51, 0xc0]) + entry(0x16, key, [1] + hash + [0, 0, 0, 0, 1, 0, 0, 0])
                + entry(0x18, [], hash))
        let parsed = try PartiallySignedTransaction(valid)
        #expect(parsed.ins[0].tapLeafScripts.first?.value.script == [.constant(1)])
        #expect(parsed.ins[0].tapDerivationPaths.first?.value.leafHashes.map(\.data) == [hash])
        #expect(parsed.ins[0].tapKeySignature?.sighashType == nil)
        #expect(parsed.ins[0].tapScriptSignatures.first?.value.sighashType == .allAnyCanPay)
        #expect(parsed.ins[0].tapMerkleRoot?.data == hash)
        #expect(try PartiallySignedTransaction(parsed.data) == parsed)
    }

    // MARK: Signing with extended keys

    static let alice = try! ExtendedKey(seed: [UInt8](repeating: 4, count: 32))
    static let bob = try! ExtendedKey(seed: [UInt8](repeating: 5, count: 32))

    /// A watch-only account key of `master` with its origin, as a coordinator has it: `[fingerprint/84h]xpub/0/*`.
    static func account(_ master: ExtendedKey) -> String {
        // A fingerprint is the first 4 bytes of a key's HASH160, read as a little-endian integer.
        let origin = (0..<4).map { UInt8(truncatingIfNeeded: master.fingerprint >> (8 * $0)) }.hex
        return "[\(origin)/84h]\(master.derive(child: 84, harden: true).neutered.serialized)/0/*"
    }

    @Test("Each signer signs with its master key, by the key origins") func extendedKeys() throws {
        let descriptor = try Descriptor(
            parsing: "wsh(multi(2,\(Self.account(Self.alice)),\(Self.account(Self.bob))))"
        ).derived(at: 3)
        var (psbt, prevout) = try Self.psbt(descriptor)
        #expect(try psbt.sign(using: Self.alice) == [0])
        #expect(psbt.ins[0].partialSignatures.count == 1)
        // Signing again adds nothing new.
        #expect(try psbt.sign(using: Self.alice) == [])

        // A key that isn't in the PSBT signs nothing.
        var stranger = psbt
        #expect(try stranger.sign(using: ExtendedKey(seed: [UInt8](repeating: 6, count: 32))) == [])
        #expect(stranger == psbt)

        #expect(try psbt.sign(using: Self.bob) == [0])
        #expect(psbt.finalize().isEmpty)
        try Self.verify(psbt, prevout)
    }

    @Test("Extended keys sign a taproot output by its key path and its leaves") func extendedKeysTaproot() throws {
        let descriptor = try Descriptor(
            parsing: "tr(\(Self.account(Self.alice)),pk(\(Self.account(Self.bob))))"
        ).derived(at: 0)
        var (psbt, prevout) = try Self.psbt(descriptor)
        #expect(try psbt.sign(using: Self.bob) == [0])
        #expect(psbt.ins[0].tapKeySignature == nil && psbt.ins[0].tapScriptSignatures.count == 1)
        #expect(try psbt.sign(using: Self.alice) == [0])
        #expect(psbt.ins[0].tapKeySignature != nil)
        #expect(psbt.finalize().isEmpty)
        // The key path is the smallest witness.
        #expect(psbt.ins[0].finalScriptWitness?.stack.count == 1)
        try Self.verify(psbt, prevout)
    }

    @Test("An account key signs by paths that start at it") func extendedKeyWithoutOrigin() throws {
        let account = try ExtendedKey(Self.xprv(1))
        let descriptor = try Descriptor(parsing: "wpkh(\(account.neutered.serialized)/0/*)").derived(at: 2)
        var (psbt, prevout) = try Self.psbt(descriptor)
        #expect(try psbt.sign(using: account) == [0])
        #expect(psbt.finalize().isEmpty)
        try Self.verify(psbt, prevout)
    }

    @Test("Signing with an extended key is all or nothing") func extendedKeySigningIsAtomic() throws {
        let descriptor = try Descriptor(parsing: "wpkh(\(Self.account(Self.alice)))").derived(at: 0)
        let prevout = TransactionOutput(value: 100_000, script: try #require(descriptor.outputScript))
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [prevout, prevout])
        let tx = Transaction(
            version: .v2, ins: [.init(outpoint: funding.outpoint(0)), .init(outpoint: funding.outpoint(1))],
            outs: [.init(value: 190_000, script: prevout.script)])
        var psbt = try PartiallySignedTransaction(tx)
        for i in psbt.ins.indices {
            psbt[input: i].witnessPreviousOutput = prevout
            try psbt.update(input: i, with: descriptor)
        }
        psbt[input: 1].sighashType = .sighash(.none)
        let unsigned = psbt
        // Input 0 signs; input 1's SIGHASH_NONE isn't allowed, so neither keeps a signature.
        #expect(throws: PartiallySignedTransactionError.sighashTypeNotAllowed) { try psbt.sign(using: Self.alice) }
        #expect(psbt == unsigned)
        #expect(try psbt.sign(using: Self.alice, allowing: [.all, .none]) == [0, 1])
    }

    static func compactSize(_ n: Int) -> [UInt8] { n < 0xfd ? [UInt8(n)] : [0xfd, UInt8(n & 0xff), UInt8(n >> 8)] }
}
