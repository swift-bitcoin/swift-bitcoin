import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// The review's appendix item: tapscript didn't enforce MINIMALIF. BIP342 makes it a consensus rule of tapscript
/// — an `OP_IF`/`OP_NOTIF` argument must be exactly empty (false) or exactly `0x01` (true) — while in segwit v0
/// it stays a policy rule behind the ``ScriptConfig/minimalIf`` flag.
struct MinimalIfTests {
    private func runTapscript(_ ops: [Script.Operation], stack: [[UInt8]]) throws(ScriptError) {
        let tx = Transaction(
            version: .v1, locktime: .disabled, ins: [.init(outpoint: .coinbase, witness: .init([]))], outs: [])
        var runtime = ScriptRuntime(.standard, tx: tx, input: 0, prevouts: [])
        try runtime.run(Script(ops), stack: stack, sigVersion: .witnessV1)
    }

    /// Non-minimal `OP_IF` arguments fail in tapscript, whatever the flags.
    @Test(
        "Tapscript rejects non-minimal IF arguments",
        arguments: [
            [UInt8]([0x00]), // A zero byte: non-empty false.
            [UInt8]([0x80]), // Negative zero.
            [UInt8]([0x02]), // Any other byte.
            [UInt8]([0x01, 0x00]), // More than one byte.
        ]
    )
    func tapscriptMinimalIf(_ argument: [UInt8]) {
        #expect(throws: ScriptError.nonMinimalBoolean) {
            try runTapscript([.if, .endIf, .constant(1)], stack: [argument])
        }
    }

    /// Minimal arguments still work in tapscript: an empty item is false, `0x01` is true.
    @Test("Tapscript accepts minimal IF arguments")
    func tapscriptAcceptsMinimalIf() throws {
        try runTapscript([.if, .endIf, .constant(1)], stack: [[]])
        try runTapscript([.if, .endIf, .constant(1)], stack: [ScriptNumber.one.data])
    }

    /// In segwit v0 the rule stays policy: non-minimal passes without the flag and fails with it.
    @Test("Segwit v0 keeps MINIMALIF as policy")
    func witnessV0MinimalIfPolicy() throws {
        let script = Script([.if, .endIf, .constant(1)])
        let stack = [[UInt8]([0x00])]

        let tx = Transaction(
            version: .v1, locktime: .disabled, ins: [.init(outpoint: .coinbase, witness: .init([]))], outs: [])

        var plainRuntime = ScriptRuntime(.standard.subtracting(.minimalIf), tx: tx, input: 0, prevouts: [])
        try plainRuntime.run(script, stack: stack, sigVersion: .witnessV0)

        var strictRuntime = ScriptRuntime(.standard, tx: tx, input: 0, prevouts: [])
        #expect(throws: ScriptError.nonMinimalBoolean) {
            try strictRuntime.run(script, stack: stack, sigVersion: .witnessV0)
        }
    }
}
