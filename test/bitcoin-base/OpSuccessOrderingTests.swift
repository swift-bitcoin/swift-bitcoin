import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// The review's appendix item: the initial stack limits ran before the `OP_SUCCESS` scan, and the final stack
/// check still applied afterwards. BIP342 (Bitcoin Core's `ExecuteWitnessScript`) scans for `OP_SUCCESSx`
/// first — "OP_SUCCESSx processing overrides everything, including stack element size limits" — and skips the
/// final stack check entirely.
struct OpSuccessOrderingTests {
    /// A taproot script-path spend whose tapscript contains an `OP_SUCCESSx` opcode.
    ///
    /// The witness carries a deliberately over-sized (over 520 bytes) initial stack item, which the
    /// `OP_SUCCESS` scan must override; the final stack is also not exactly one true element, which the check
    /// must skip.
    @Test("OP_SUCCESS overrides the initial stack limits and the final stack check")
    func opSuccessOverridesEverything() throws {
        let internalKey = SecretKey().xOnlyPublicKey

        let tapscript = Script([.success(80)])
        let tree = TapscriptTree.leaf(TapscriptTree.Leaf(tapscript))
        let prevout = TransactionOutput(
            value: 100_000, script: .payToTaproot(internalKey: internalKey, script: tree))
        let controlBlock = try #require(tree.controlBlock(forLeafAt: 0, internalKey: internalKey)).serialized

        // An over-520-byte stack item, which the OP_SUCCESS scan takes precedence over.
        let oversizedItem = [UInt8](repeating: 0xab, count: 600)
        let spend = Transaction(
            ins: [
                .init(
                    outpoint: .coinbase,
                    witness: .init([oversizedItem, tapscript.data, controlBlock]))
            ],
            outs: [.init(value: 100_000, script: .payToTaproot(internalKey: internalKey))])

        // OP_SUCCESS is non-standard policy, discouraged under the standard flags — remove the policy flag so
        // consensus behavior is observable.
        #expect(throws: Never.self) {
            try spend.verifyScripts(prevouts: [prevout], config: .standard.subtracting(.discourageOpSuccess))
        }
    }

    /// Without an `OP_SUCCESSx`, the initial stack limits still apply to a tapscript.
    @Test("A tapscript without OP_SUCCESS still enforces the initial stack element size limit")
    func tapscriptStillEnforcesStackLimits() throws {
        let internalKey = SecretKey().xOnlyPublicKey

        let tapscript = Script([.constant(1)])
        let tree = TapscriptTree.leaf(TapscriptTree.Leaf(tapscript))
        let prevout = TransactionOutput(
            value: 100_000, script: .payToTaproot(internalKey: internalKey, script: tree))
        let controlBlock = try #require(tree.controlBlock(forLeafAt: 0, internalKey: internalKey)).serialized

        let oversizedItem = [UInt8](repeating: 0xab, count: 600)
        let spend = Transaction(
            ins: [
                .init(
                    outpoint: .coinbase,
                    witness: .init([oversizedItem, tapscript.data, controlBlock]))
            ],
            outs: [.init(value: 100_000, script: .payToTaproot(internalKey: internalKey))])

        #expect(throws: Transaction.ScriptVerificationError.self) {
            try spend.verifyScripts(prevouts: [prevout], config: .standard)
        }
    }
}
