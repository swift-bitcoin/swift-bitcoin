import BitcoinCrypto
import Testing

@testable import BitcoinBase

/// BIP341 signature encoding, checked against Bitcoin Core's `CheckSchnorrSignature` and `SignatureHashSchnorr`:
/// a 64-byte signature means `SIGHASH_DEFAULT`; a 65-byte one carries an explicit hash type which must be one of
/// 0x01–0x03 or 0x81–0x83 (an explicit 0x00 is rejected); `SIGHASH_SINGLE` needs an output at the input's index.
struct SchnorrSignatureExtendedTests {
    private let signatureBytes = (0..<64).map { UInt8($0) }

    @Test("64-byte Schnorr signatures use the default sighash type")
    func defaultWithoutMarker() throws {
        let sig = SchnorrSignature(signatureBytes)!
        let extended = try SchnorrSignature.Extended(signatureBytes)

        #expect(extended.sig == sig)
        #expect(extended.sighashType == nil)
        #expect(extended.data == signatureBytes)
        #expect(SchnorrSignature.Extended(sig).data.count == 64)
    }

    @Test("An explicit 0x00 sighash byte is rejected")
    func defaultWithMarker() throws {
        let data = signatureBytes + [0x00]
        #expect(throws: ScriptError.invalidSchnorrSighashType) { try SchnorrSignature.Extended(data) }
        #expect(throws: ScriptError.invalidSchnorrSighashType) { try SchnorrSignature.Extended(data.span) }
    }

    @Test("Undefined sighash bytes are rejected", arguments: [0x04, 0x05, 0x7f, 0x80, 0x84, 0xc1, 0xff] as [UInt8])
    func undefinedMarker(_ byte: UInt8) throws {
        #expect(throws: ScriptError.invalidSchnorrSighashType) {
            try SchnorrSignature.Extended(signatureBytes + [byte])
        }
    }

    @Test("Defined sighash bytes are preserved", arguments: [0x01, 0x02, 0x03, 0x81, 0x82, 0x83] as [UInt8])
    func definedMarker(_ byte: UInt8) throws {
        let sig = SchnorrSignature(signatureBytes)!
        let extended = try SchnorrSignature.Extended(sig.data + [byte])

        #expect(extended.sig == sig)
        #expect(extended.sighashType?.value == byte)
        #expect(extended.data == sig.data + [byte])
    }

    @Test("Other lengths are rejected", arguments: [0, 1, 63, 66])
    func wrongLength(_ count: Int) throws {
        #expect(throws: ScriptError.invalidSchnorrSignatureFormat) {
            try SchnorrSignature.Extended([UInt8](repeating: 1, count: count))
        }
    }

    // MARK: - Spends

    private let secretKey = SecretKey([UInt8](repeating: 0x2a, count: 32))!

    /// Two P2TR inputs locked to `secretKey` (by key path, or by a `<key> OP_CHECKSIG` leaf) and `outputs` outputs.
    private func spending(leaf: Bool, outputs: Int) -> (Transaction, [TransactionOutput], TapscriptTree) {
        let internalKey = secretKey.taprootInternalKey
        let tree = TapscriptTree([Script([.pushBytes([UInt8](internalKey.xOnlyData)), .checkSig]).data], leafVersion: 0xc0)
        let prevout = TransactionOutput(
            value: 100_000, script: .payToTaproot(internalKey: internalKey, script: leaf ? tree : nil))
        let funding = Transaction(ins: [], outs: [prevout, prevout])
        let tx = Transaction(
            ins: [.init(outpoint: .init(tx: funding.id, out: 0)), .init(outpoint: .init(tx: funding.id, out: 1))],
            outs: .init(repeating: .init(value: 90_000), count: outputs))
        return (tx, [prevout, prevout], tree)
    }

    /// Signs `input` with `sighashType` and appends `suffix` to the 64-byte signature.
    private func verify(
        leaf: Bool, input: Int = 0, outputs: Int = 2, sighashType: SighashType? = nil, suffix: [UInt8] = []
    ) throws {
        var (tx, prevouts, tree) = spending(leaf: leaf, outputs: outputs)
        let (_, leafHashes, controlBlocks) = secretKey.taprootInternalKey.computeControlBlocks(tree)
        let sighash = SignatureHash.Taproot(
            tx: tx, input: input, sighashType: sighashType, prevouts: prevouts,
            tapscriptExtension: leaf ? .init(tapLeafHash: leafHashes[0]) : nil)
        let signingKey = leaf ? secretKey : secretKey.taprootSecretKey()
        let sig = SchnorrSignature(hash: sighash.data, secretKey: signingKey).data + suffix
        guard case .leaf(_, let script) = tree else { fatalError() }
        tx.ins[input].witness = .init(leaf ? [sig, script, controlBlocks[0]] : [sig])
        var runtime = ScriptRuntime(.standard, tx: tx, input: input, prevouts: prevouts)
        try tx.verifyScript(&runtime)
    }

    @Test("Spends accept 64-byte default signatures and 65-byte explicit ones", arguments: [false, true])
    func validSpends(leaf: Bool) throws {
        try verify(leaf: leaf)
        for type in [SighashType.all, .none, .single, .allAnyCanPay, .noneAnyCanPay, .singleAnyCanPay] {
            try verify(leaf: leaf, sighashType: type, suffix: [type.value])
            try verify(leaf: leaf, input: 1, sighashType: type, suffix: [type.value])
        }
    }

    @Test("Spends reject an explicit 0x00 and undefined sighash bytes", arguments: [false, true])
    func invalidHashTypes(leaf: Bool) throws {
        // A valid default signature, but with the 0x00 written out.
        #expect(throws: ScriptError.invalidSchnorrSighashType) { try verify(leaf: leaf, suffix: [0x00]) }
        #expect(throws: ScriptError.invalidSchnorrSighashType) { try verify(leaf: leaf, suffix: [0x04]) }
        #expect(throws: ScriptError.invalidSchnorrSighashType) { try verify(leaf: leaf, suffix: [0x84]) }
    }

    @Test("SIGHASH_SINGLE without a corresponding output fails instead of trapping", arguments: [false, true])
    func singleWithoutOutput(leaf: Bool) throws {
        // Input 1 has no output 1; the signature hash is undefined, so whatever was signed is rejected.
        for type in [SighashType.single, .singleAnyCanPay] {
            #expect(throws: ScriptError.invalidSchnorrSighashType) {
                try verify(leaf: leaf, input: 1, outputs: 1, sighashType: .all, suffix: [type.value])
            }
        }
        try verify(leaf: leaf, input: 0, outputs: 1, sighashType: .single, suffix: [SighashType.single.value])
    }

    @Test(
        "Spends of an output key that is not on the curve fail",
        // x = 5 has no point on secp256k1; 0xff…ff is not below the field size.
        arguments: [[UInt8](repeating: 0, count: 31) + [5], [UInt8](repeating: 0xff, count: 32)])
    func offCurveOutputKey(_ outputKey: [UInt8]) throws {
        let prevout = TransactionOutput(value: 100_000, script: [.constant(1), .pushBytes(outputKey)])
        let funding = Transaction(ins: [], outs: [prevout])
        var tx = Transaction(ins: [.init(outpoint: .init(tx: funding.id, out: 0))], outs: [.init(value: 90_000)])

        // Key path: any well-formed signature.
        let sighash = SignatureHash.Taproot(tx: tx, input: 0, prevouts: [prevout])
        tx.ins[0].witness = .init([SchnorrSignature(hash: sighash.data, secretKey: secretKey).data])
        var runtime = ScriptRuntime(.standard, tx: tx, input: 0, prevouts: [prevout])
        #expect(throws: ScriptError.invalidSchnorrSignature) { try tx.verifyScript(&runtime) }

        // Script path: a valid internal key and leaf can never commit to it.
        let tree = TapscriptTree([[0x51]], leafVersion: 0xc0)  // OP_TRUE
        let (_, _, controlBlocks) = secretKey.taprootInternalKey.computeControlBlocks(tree)
        tx.ins[0].witness = .init([[0x51], controlBlocks[0]])
        runtime = ScriptRuntime(.standard, tx: tx, input: 0, prevouts: [prevout])
        #expect(throws: ScriptError.invalidTaprootTweak) { try tx.verifyScript(&runtime) }
    }

    @Test(
        "Tapscript CHECKSIG against a 32-byte key that is not on the curve fails",
        arguments: [[UInt8](repeating: 0, count: 31) + [5], [UInt8](repeating: 0xff, count: 32)],
        [ScriptConfig.standard, .mandatory])
    func offCurveTapscriptKey(_ key: [UInt8], config: ScriptConfig) throws {
        // A 32-byte key is a BIP340 key whatever its value. Were it taken as an unknown key type once the
        // initializer rejects it, its signature would be considered valid, which Bitcoin Core never does.
        let internalKey = secretKey.taprootInternalKey
        let script = Script([.pushBytes(key), .checkSig]).data
        let tree = TapscriptTree([script], leafVersion: 0xc0)
        let prevout = TransactionOutput(value: 100_000, script: .payToTaproot(internalKey: internalKey, script: tree))
        let funding = Transaction(ins: [], outs: [prevout])
        var tx = Transaction(ins: [.init(outpoint: .init(tx: funding.id, out: 0))], outs: [.init(value: 90_000)])
        let (_, leafHashes, controlBlocks) = internalKey.computeControlBlocks(tree)
        let sighash = SignatureHash.Taproot(
            tx: tx, input: 0, prevouts: [prevout], tapscriptExtension: .init(tapLeafHash: leafHashes[0]))
        let sig = SchnorrSignature(hash: sighash.data, secretKey: secretKey).data
        tx.ins[0].witness = .init([sig, script, controlBlocks[0]])
        var runtime = ScriptRuntime(config, tx: tx, input: 0, prevouts: [prevout])
        #expect(throws: ScriptError.invalidSchnorrSignature) { try tx.verifyScript(&runtime) }

        // An empty signature isn't checked against the key: CHECKSIG pushes false and the script fails cleanly.
        tx.ins[0].witness = .init([[], script, controlBlocks[0]])
        runtime = ScriptRuntime(config, tx: tx, input: 0, prevouts: [prevout])
        #expect(throws: (any Error).self) { try tx.verifyScript(&runtime) }
    }
}
