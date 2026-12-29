import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// The review's appendix item: the 520-byte push limit was only checked for executed pushes in witness
/// scripts, and the 1,000-element stack limit was skipped for legacy scripts. Bitcoin Core checks the read push
/// data before any branch or execution consideration, and the stack limit after every opcode, in every script
/// version.
struct ScriptLimitsTests {
    /// `OP_PUSHDATA2` carrying 521 bytes: encodable, so only the element size rule can reject it.
    private static let oversizedPush = Script.Operation.pushData2([UInt8](repeating: 0xab, count: 521))

    /// A push over 520 bytes fails the script even inside an unexecuted branch, in every script version.
    @Test(
        "An oversized push fails in unexecuted branches in every script version",
        arguments: [SigVersion.base, .witnessV0, .witnessV1]
    )
    func oversizedPushUnexecuted(sigVersion: SigVersion) throws {
        let tx = Transaction(
            version: .v1, locktime: .disabled, ins: [.init(outpoint: .coinbase, witness: .init([]))], outs: [])
        var runtime = ScriptRuntime(.standard, tx: tx, input: 0, prevouts: [])
        #expect(throws: ScriptError.stackMaxElementSizeExceeded) {
            try runtime.run(
                Script([.zero, .if, Self.oversizedPush, .endIf, .constant(1)]),
                stack: [], sigVersion: sigVersion)
        }
    }

    /// An oversized push fails when executed too, including in a legacy script where it used to be allowed.
    @Test("An oversized push fails when executed")
    func oversizedPushExecuted() throws {
        var stack = [[UInt8]]()
        #expect(throws: ScriptError.stackMaxElementSizeExceeded) {
            try Script([Self.oversizedPush]).run(&stack)
        }
    }

    /// A push of exactly 520 bytes is fine.
    @Test("A 520-byte push is fine")
    func maxPushSucceeds() throws {
        var stack = [[UInt8]]()
        try Script([.pushData2([UInt8](repeating: 0xab, count: 520))]).run(&stack)
        #expect(stack.count == 1 && stack[0].count == 520)
    }

    /// The 1,000-element stack limit applies to legacy scripts too: 1,001 pushes fail where 1,000 pass.
    @Test("The stack element limit applies to legacy scripts")
    func legacyStackLimit() throws {
        var thousandStack = [[UInt8]]()
        try Script((0..<1000).map { _ in .constant(1) }).run(&thousandStack)
        #expect(thousandStack.count == 1000)

        var thousandOneStack = [[UInt8]]()
        #expect(throws: ScriptError.stacksLimitExceeded) {
            try Script((0..<1001).map { _ in .constant(1) }).run(&thousandOneStack)
        }
    }
}
