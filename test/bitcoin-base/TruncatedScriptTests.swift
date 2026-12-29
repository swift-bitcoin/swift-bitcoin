import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// The review's appendix item: a push at the end of a script that announces more data than follows it was
/// ignored — its bytes were kept aside and the script ran as if they weren't there. Bitcoin Core's `GetOp`
/// fails reading such a tail, so the script fails when run (BAD_OPCODE), in every script version.
struct TruncatedScriptTests {
    /// Builds a script whose bytes end in `0x04 0x01 0x02`: a push announcing four bytes with only two following.
    private var truncatedScriptData: [UInt8] {
        [0x51, 0x52, 0x04, 0x01, 0x02] // OP_1 OP_2 <push of 4, only 2 present>
    }

    @Test(
        "A truncated push at the end of a script fails in every script version",
        arguments: [
            SigVersion.base, .witnessV0, .witnessV1,
        ])
    func truncatedPushFails(sigVersion: SigVersion) throws {
        let script = try Script(truncatedScriptData)
        #expect(!script.unparsable.isEmpty)

        let tx = Transaction(
            version: .v1, locktime: .disabled, ins: [.init(outpoint: .coinbase, witness: .init([]))], outs: [])
        var runtime = ScriptRuntime(.standard, tx: tx, input: 0, prevouts: [])
        #expect(throws: ScriptError.unknownOperation) {
            try runtime.run(script, stack: [], sigVersion: sigVersion)
        }
    }

    /// An `OP_SUCCESSx` opcode takes precedence over the unparsable tail, as in Bitcoin Core's `OP_SUCCESS` scan.
    @Test("OP_SUCCESS takes precedence over a truncated tail")
    func opSuccessOverridesTruncatedTail() throws {
        // OP_SUCCESS80 followed by a push announcing four bytes with only two present.
        let script = try Script([0x50, 0x04, 0x01, 0x02])
        #expect(!script.unparsable.isEmpty)

        let config = ScriptConfig.standard.subtracting(.discourageOpSuccess)
        var runtime = ScriptRuntime(
            config,
            tx: .init(
                version: .v1, locktime: .disabled, ins: [.init(outpoint: .coinbase, witness: .init([]))], outs: []),
            input: 0, prevouts: [])
        try runtime.run(script, stack: [], sigVersion: .witnessV1)
        #expect(runtime.tapscriptSucceeded)
    }

    /// A script that fully parses is unaffected.
    @Test("A well-formed script still runs")
    func wellFormedScriptRuns() throws {
        var stack = [[UInt8]]()
        try Script([0x51, 0x52, 0x60]).run(&stack) // OP_1 OP_2 OP_16
        #expect(stack == .withConstants([1, 2, 16]))
    }
}
