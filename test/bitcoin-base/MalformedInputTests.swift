import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// Out-of-range values given to Base's public API: they return `nil` or throw instead of trapping, and values that
/// used to trap or encode wrongly now behave as Bitcoin Core does.
struct MalformedInputTests {
    // MARK: - Wire fields

    @Test("Versions above Int32.max compare without trapping")
    func versionRange() {
        let high = Transaction.Version(rawValue32: 0x8000_0000)
        #expect(high > .v3)
        #expect(.v3 < high)
        #expect(high == Transaction.Version(rawValue32: 0x8000_0000))
        #expect(high != .v3)
    }

    @Test("A locktime outside 32 bits is rejected")
    func locktimeRange() {
        #expect(Transaction.Locktime(rawValue: -1) == nil)
        #if !arch(wasm32) // On wasm32 `Int` is 32-bit: values over `Int.max` can't be expressed as `Int`.
            #expect(Transaction.Locktime(rawValue: Int(UInt32.max) + 1) == nil)
            #expect(Transaction.Locktime(rawValue: Int(UInt32.max)) == .maxClock)
        #endif
        #expect(Transaction.Locktime(rawValue: 0) == .disabled)
    }

    @Test("The latest clock locktime is the largest 32-bit value")
    func maxClock() {
        #expect(Transaction.Locktime.maxClock.rawValue32 == .max)
        #if !arch(wasm32) // `rawValue` and `secondsSince1970` trap on 32-bit platforms for this value (documented).
            #expect(Transaction.Locktime.maxClock.rawValue == 0xffff_ffff)
            #expect(Transaction.Locktime.maxClock.secondsSince1970 == 0xffff_ffff)
        #endif
    }

    @Test("A time lock time past 2038 is safe to inspect in 64 bits")
    func post2038Locktime() {
        let locktime = Transaction.Locktime(rawValue32: 0x8000_0000)
        #expect(locktime.secondsSince1970Value == 0x8000_0000)
        #expect(Transaction.Locktime.maxClock.secondsSince1970Value == Int64(UInt32.max))
        #expect(Transaction.Locktime.maxBlock.secondsSince1970Value == nil)
    }

    @Test("A sequence outside 32 bits is rejected")
    func sequenceRange() {
        #expect(Transaction.Input.Sequence(rawValue: -1) == nil)
        #if !arch(wasm32) // On wasm32 `Int` is 32-bit: values over `Int.max` can't be expressed as `Int`.
            #expect(Transaction.Input.Sequence(rawValue: Int(UInt32.max) + 1) == nil)
            #expect(Transaction.Input.Sequence(rawValue: Int(UInt32.max)) == .final)
        #endif
    }

    @Test("A relative locktime in seconds sets the BIP68 time flag")
    func sequenceSeconds() throws {
        let sequence = try #require(Transaction.Input.Sequence(locktimeSeconds: 512 * 10))
        #expect(sequence.rawValue == 1 << 22 | 10)
        #expect(!sequence.isLocktimeBlocks)
        #expect(sequence.locktimeSeconds == 512 * 10)
        #expect(Transaction.Input.Sequence(locktimeSeconds: 0) == .zeroLocktimeSeconds)
    }

    @Test("An output index outside 32 bits is rejected")
    func outpointRange() {
        #expect(Outpoint(tx: .zero, out: -1) == nil)
        #if !arch(wasm32) // On wasm32 `Int` is 32-bit: values over `Int.max` can't be expressed as `Int`.
            #expect(Outpoint(tx: .zero, out: Int(UInt32.max) + 1) == nil)
            #expect(Outpoint(tx: .zero, out: Int(UInt32.max)) != nil)
        #endif
    }

    @Test("A block header field that doesn't fit its encoding is rejected")
    func blockFields() {
        // On wasm32 `Int` is 32-bit: values over `Int.max` (and 64-bit extremes of `Int32`) can't be expressed as `Int`.
        #if !arch(wasm32)
            #expect(Block(version: Int(Int32.max) + 1, previous: .zero, merkleRoot: .zero, compactTarget: 0) == nil)
            #expect(Block(version: Int(Int32.min) - 1, previous: .zero, merkleRoot: .zero, compactTarget: 0) == nil)
            #expect(Block(previous: .zero, merkleRoot: .zero, compactTarget: -1) == nil)
            #expect(Block(previous: .zero, merkleRoot: .zero, compactTarget: Int(UInt32.max) + 1) == nil)
            #expect(Block(previous: .zero, merkleRoot: .zero, compactTarget: 0, nonce: -1) == nil)
            #expect(Block(previous: .zero, merkleRoot: .zero, compactTarget: 0, nonce: Int(UInt32.max) + 1) == nil)
        #endif
        #expect(
            Block(previous: .zero, merkleRoot: .zero, time: Date(timeIntervalSince1970: -1), compactTarget: 0) == nil)
        #expect(
            Block(
                previous: .zero, merkleRoot: .zero, time: Date(timeIntervalSince1970: Double(UInt32.max) + 1),
                compactTarget: 0) == nil)
    }

    @Test("A block's time is rounded down to the second")
    func blockTime() throws {
        let block = try #require(
            Block(previous: .zero, merkleRoot: .zero, time: Date(timeIntervalSince1970: 1.75), compactTarget: 0))
        #expect(block.time == Date(timeIntervalSince1970: 1))
        #expect(try Block(block.data) == block)
    }

    // MARK: - Script operations

    @Test("A push whose data doesn't fit its opcode can't be encoded or run")
    func invalidPush() {
        let tooLong = Script.Operation.pushBytes(.init(repeating: 1, count: 76))
        #expect(!tooLong.isEncodable)
        #expect(!Script.Operation.pushBytes([]).isEncodable)
        #expect(!Script.Operation.constant(17).isEncodable)
        #expect(!Script.Operation.success(1).isEncodable)
        #expect(Script.Operation.pushBytes(.init(repeating: 1, count: 75)).isEncodable)

        var stack = [[UInt8]]()
        #expect(throws: ScriptError.unknownOperation) {
            try Script([tooLong]).run(&stack)
        }
    }

    @Test("A non-minimal push encodes as its smallest canonical opcode")
    func nonMinimalPushEncoding() {
        let data = [UInt8](repeating: 0x42, count: Int(UInt16.max) + 1)
        let script = Script([.pushData2(data)])
        #expect(!script.ops[0].isEncodable)
        #expect(script.data == Script([.pushData4(data)]).data)
    }

    @Test(
        "Minimal number encoding works for any Int",
        arguments: [
            (0x80, [0x80, 0x00]),
            (-0x80, [0x80, 0x80]),
            (-17, [0x91]),
        ] as [(Int, [UInt8])])
    func minimalNumber(value: Int, expected: [UInt8]) {
        let op = Script.Operation.encodeMinimally(value)
        #expect(op == .pushBytes(expected))
        #expect(op.isEncodable)
    }

    #if !arch(wasm32) // `Int.max`/`Int.min` expectations assume 64-bit `Int`.
        @Test(
            "Minimal number encoding works for the extremes of 64-bit Int",
            arguments: [
                (Int.max, [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x7f]),
                (Int.min, [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x80, 0x80]),
                (Int.min + 1, [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff]),
            ] as [(Int, [UInt8])])
        func minimalNumber64BitExtremes(value: Int, expected: [UInt8]) {
            let op = Script.Operation.encodeMinimally(value)
            #expect(op == .pushBytes(expected))
            #expect(op.isEncodable)
        }
    #endif

    @Test("Small numbers encode as their constant opcodes")
    func minimalSmallNumber() {
        #expect(Script.Operation.encodeMinimally(0) == .zero)
        #expect(Script.Operation.encodeMinimally(-1) == .oneNegate)
        #expect(Script.Operation.encodeMinimally(16) == .constant(16))
    }

    // MARK: - Scripts

    @Test("A P2SH input script counts the redeem script's sigops like Bitcoin Core")
    func p2shSigopCount() throws {
        let redeemScript: Script = [.checkSig, .checkSig]
        let p2sh = Script.payToScriptHash(redeemScript)
        #expect(p2sh.sigopCount(inputScript: [.zero, .encodeMinimally(redeemScript.data)]) == 2)
        // An operation other than a push.
        #expect(p2sh.sigopCount(inputScript: [.noOp, .encodeMinimally(redeemScript.data)]) == 0)
        // No pushes.
        #expect(p2sh.sigopCount(inputScript: .empty) == 0)
        // Bytes that don't parse: a 5-byte push with one byte.
        let truncated = try Script([0x05, 0x01])
        #expect(!truncated.unparsable.isEmpty)
        #expect(p2sh.sigopCount(inputScript: truncated) == 0)
        // A redeem script that doesn't parse completely counts what it can.
        #expect(p2sh.sigopCount(inputScript: [.pushBytes([0xac, 0x05])]) == 1)
    }

    @Test("A multisig script with too many keys or a bad threshold is nil")
    func multisigLimits() {
        let keys = (0..<21).map { _ in SecretKey().publicKey }
        #expect(Script.payToMultisig(1, of: keys) == nil)
        #expect(Script.payToMultisig(1, of: Array(keys.prefix(20))) != nil)
        #expect(Script.payToMultisig(3, of: Array(keys.prefix(2))) == nil)
        #expect(Script.payToMultisig(-1, of: Array(keys.prefix(2))) == nil)
    }

    @Test("A taproot output takes an internal key with an odd Y coordinate")
    func taprootOddY() {
        var key = SecretKey().publicKey
        while key.hasEvenY { key = SecretKey().publicKey }
        #expect(Script.payToTaproot(internalKey: key) == Script.payToTaproot(internalKey: key.evenY))
    }

    @Test("A tapscript tree takes any number of leaves", arguments: [1, 2, 3, 8, 9, 17])
    func tapscriptTreeLeaves(count: Int) throws {
        let scripts = (0..<count).map { Script([.encodeMinimally($0), .drop, .constant(1)]) }
        let tree = try #require(TapscriptTree(scripts))
        #expect(tree.leaves.map(\.script) == scripts)
        #expect(TapscriptTree([Script]()) == nil)

        // Every leaf spends with its control block.
        let internalKey = SecretKey().publicKey
        let prevout = TransactionOutput(value: 1, script: .payToTaproot(internalKey: internalKey, script: tree))
        for (i, script) in scripts.enumerated() {
            let controlBlock = try #require(tree.controlBlock(forLeafAt: i, internalKey: internalKey))
            let tx = Transaction(
                version: .v2,
                ins: [.init(outpoint: .coinbase, witness: .init([script.serialized, controlBlock.serialized]))],
                outs: [])
            #expect(throws: Never.self) { try tx.verifyScripts(prevouts: [prevout]) }
        }
        #expect(tree.controlBlock(forLeafAt: count, internalKey: internalKey) == nil)
    }

    // MARK: - Signature hashes and verification

    static let tx = Transaction(
        version: .v2, ins: [.init(outpoint: .coinbase), .init(outpoint: .coinbase)],
        outs: [.init(value: 100)])
    static let prevout = TransactionOutput(value: 200, script: .payToTaproot(internalKey: SecretKey().publicKey))

    @Test("A legacy signature hash for an input the transaction doesn't have throws")
    func legacySighash() {
        #expect(throws: Transaction.SignatureHashError.inputOutOfRange) {
            try Self.tx.legacySignatureHash(input: 2, sighashType: .all, scriptCode: .empty)
        }
    }

    @Test("A segwit signature hash checks the input and the script code")
    func segwitSighash() {
        #expect(throws: Transaction.SignatureHashError.inputOutOfRange) {
            try Self.tx.segwitSignatureHash(input: -1, sighashType: .all, scriptCode: .empty, prevout: Self.prevout)
        }
        #expect(throws: Transaction.SignatureHashError.missingScriptCode) {
            try Self.tx.segwitSignatureHash(input: 0, sighashType: .all, prevout: Self.prevout)
        }
    }

    @Test("A taproot signature hash checks the input, the previous outputs and SIGHASH_SINGLE")
    func taprootSighash() throws {
        let prevouts = [Self.prevout, Self.prevout]
        #expect(throws: Transaction.SignatureHashError.inputOutOfRange) {
            try Self.tx.taprootSignatureHash(input: 2, prevouts: prevouts)
        }
        #expect(throws: Transaction.SignatureHashError.prevoutsMismatch) {
            try Self.tx.taprootSignatureHash(input: 0, prevouts: [Self.prevout])
        }
        #expect(throws: Transaction.SignatureHashError.noOutputForSingle) {
            try Self.tx.taprootSignatureHash(input: 1, sighashType: .single, prevouts: prevouts)
        }
        #expect(try Self.tx.taprootSignatureHash(input: 0, sighashType: .single, prevouts: prevouts).count == 32)
    }

    @Test("A leaf hash has 32 bytes; a tapscript extension takes a 32-bit code separator position")
    func tapscriptExtension() throws {
        let bytes = [UInt8](repeating: 1, count: 32)
        #expect(TapLeafHash(bytes.dropLast()) == nil)
        #expect(TapNodeHash(bytes + [1]) == nil)
        let leafHash = try #require(TapLeafHash(bytes[...]))
        #expect(leafHash.bytes == bytes)
        #expect(TapscriptExtension(tapLeafHash: leafHash) != nil)
        #expect(TapscriptExtension(tapLeafHash: leafHash, codeSeparatorPosition: -1) == nil)
        #if !arch(wasm32) // On wasm32 `Int` is 32-bit: values over `Int.max` can't be expressed as `Int`.
            #expect(TapscriptExtension(tapLeafHash: leafHash, codeSeparatorPosition: Int(UInt32.max) + 1) == nil)
        #endif
    }

    @Test("A control block is a valid x-only key and up to 128 path hashes after its first byte")
    func controlBlockParts() throws {
        let tree = try #require(TapscriptTree([Script([.constant(1)]), Script([.constant(2)])]))
        let secretKey = SecretKey()
        let controlBlock = try #require(tree.controlBlock(forLeafAt: 0, internalKey: secretKey.publicKey))
        #expect(controlBlock.leafVersion == TapscriptTree.Leaf.tapscriptVersion)
        #expect(controlBlock.internalKey == secretKey.xOnlyPublicKey)
        #expect(controlBlock.path == [TapNodeHash(tree.leaves[1].hash)])
        #expect(ControlBlock(controlBlock.serialized) == controlBlock)
        #expect(ControlBlock(controlBlock.serialized.dropLast()) == nil)
        #expect(ControlBlock([0xc0] + [UInt8](repeating: 0, count: 32)) == nil) // Not a point on the curve.
        #expect(ControlBlock(controlBlock.serialized + [UInt8](repeating: 1, count: 32 * 128)) == nil)
    }

    @Test("Verifying scripts with one previous output too few or too many fails")
    func verifyScriptsPrevouts() {
        #expect(throws: Transaction.ScriptVerificationError.prevoutsMismatch) {
            try Self.tx.verifyScripts(prevouts: [Self.prevout])
        }
        #expect(throws: Transaction.ScriptVerificationError.prevoutsMismatch) {
            try Self.tx.verifyScripts(prevouts: [Self.prevout, Self.prevout, Self.prevout])
        }
    }

    // MARK: - Script execution

    @Test("A P2WSH input with an empty witness fails")
    func p2wshEmptyWitness() {
        let prevout = TransactionOutput(value: 1, script: .payToWitnessScriptHash([.constant(1)]))
        let tx = Transaction(version: .v2, ins: [.init(outpoint: .coinbase)], outs: [])
        #expect(throws: Transaction.ScriptVerificationError.scriptFailure(input: 0, error: .missingWitness)) {
            try tx.verifyScripts(prevouts: [prevout])
        }
    }

    @Test("A script with unparsable bytes fails to run, as in Bitcoin Core's BAD_OPCODE")
    func unparsableScriptCode() {
        var script = Script([.pushBytes(SecretKey().publicKey.compressedRepresentation), .checkSig])
        script.unparsable = [0x05]
        // A well-formed DER signature with the SIGHASH_ALL byte, which doesn't match.
        let signature: [UInt8] = [0x30, 0x06, 0x02, 0x01, 0x01, 0x02, 0x01, 0x01, 0x01]
        // Bitcoin Core's GetOp fails reading the unparsable tail before any signature check runs.
        #expect(throws: ScriptError.unknownOperation) { try script.run([], stack: [signature]) }
    }

    @Test(
        "A multisig's key and signature counts are checked against the stack",
        arguments: [
            ([.zero, .zero, .zero, .zero, .constant(16)], ScriptError.missingMultisigArgument),
            ([.zero, .zero, .zero, .zero, .oneNegate], .maxPublicKeysExceeded),
            ([.zero, .zero, .zero, .encodeMinimally(21)], .maxPublicKeysExceeded),
            ([.zero, .zero, .constant(2), .zero], .invalidSignatureCount),
            ([.zero, .oneNegate, .zero], .invalidSignatureCount),
            ([.zero, .zero], .missingMultisigArgument),
            ([.zero], .missingMultisigArgument),
        ] as [([Script.Operation], ScriptError)])
    func multisigCounts(arguments: [Script.Operation], expected: ScriptError) {
        #expect(throws: expected) { try Script(arguments + [.checkMultisig]).run() }
    }

    @Test("A 0-of-0 multisig succeeds, as in Bitcoin Core")
    func multisigZeroOfZero() throws {
        #expect(try Script([.zero, .zero, .zero, .checkMultisig]).run() == [[1]])
    }

    @Test("Running a script for an input the transaction doesn't have throws")
    func runInputOutOfRange() {
        #expect(throws: ScriptError.prevoutsMismatch) { try Script([.constant(1)]).run(input: 1) }
        #expect(throws: ScriptError.prevoutsMismatch) {
            try Script([.constant(1)]).run(prevouts: [Self.prevout, Self.prevout])
        }
    }

    @Test("A segwit signature check without previous outputs throws")
    func segwitCheckSigWithoutPrevouts() {
        let signature: [UInt8] = [0x30, 0x06, 0x02, 0x01, 0x01, 0x02, 0x01, 0x01, 0x01]
        let script = Script([.pushBytes(SecretKey().publicKey.compressedRepresentation), .checkSig])
        #expect(throws: ScriptError.prevoutsMismatch) {
            try script.run([], stack: [signature], sigVersion: .witnessV0)
        }
    }

    @Test("A tapscript runs on its own, signature checks included")
    func tapscriptOnItsOwn() {
        let secretKey = SecretKey()
        let script = Script([.pushBytes(Array(secretKey.xOnlyPublicKey.xOnlyRepresentation)), .checkSig])
        #expect(throws: ScriptError.prevoutsMismatch) {
            try script.run(stack: [[UInt8](repeating: 1, count: 64)], sigVersion: .witnessV1)
        }
        #expect(throws: Never.self) {
            _ = try Script([.success(80)]).run(.standard.subtracting(.discourageOpSuccess), sigVersion: .witnessV1)
        }
    }
}
