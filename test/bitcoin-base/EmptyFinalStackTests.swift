import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// The review's appendix item: a script ending with an empty stack passed verification. Bitcoin Core requires a
/// non-empty stack whose top element is true (`EVAL_FALSE_NO_RESULT` / `EVAL_FALSE`), and the clean-stack
/// policy rule only masks the bug under the standard flags.
struct EmptyFinalStackTests {
    /// A scriptPubKey that consumes everything the scriptSig pushed, leaving an empty stack.
    @Test("An empty final stack fails, base and P2SH paths")
    func emptyFinalStackFails() throws {
        // Base path: `OP_1 OP_DROP` leaves nothing.
        let baseTx = Transaction(
            ins: [.init(outpoint: .coinbase, script: Script([.constant(1)]))], outs: [])
        let basePrevout = TransactionOutput(value: 1, script: Script([.drop]))
        #expect(throws: Transaction.ScriptVerificationError.scriptFailure(input: 0, error: .falseReturned)) {
            try baseTx.verifyScripts(prevouts: [basePrevout], config: [])
        }

        // P2SH path: the redeem script `OP_DROP` consumes what's left under the pushed redeem script.
        let redeem = Script([.drop])
        let p2shTx = Transaction(
            ins: [
                .init(
                    outpoint: .coinbase,
                    script: Script([.constant(1), .pushBytes(redeem.data)]))
            ], outs: [])
        let p2shPrevout = TransactionOutput(value: 1, script: .payToScriptHash(redeem))
        #expect(throws: Transaction.ScriptVerificationError.scriptFailure(input: 0, error: .falseReturned)) {
            try p2shTx.verifyScripts(prevouts: [p2shPrevout], config: .init([.payToScriptHash]))
        }
    }

    /// A non-empty true final stack still passes without the clean-stack policy rule.
    @Test("A non-empty true final stack still passes")
    func trueFinalStackPasses() throws {
        let tx = Transaction(
            ins: [.init(outpoint: .coinbase, script: Script([.constant(1)]))], outs: [])
        let prevout = TransactionOutput(value: 1, script: Script([.constant(1)]))
        #expect(throws: Never.self) {
            try tx.verifyScripts(prevouts: [prevout], config: [])
        }
    }
}
