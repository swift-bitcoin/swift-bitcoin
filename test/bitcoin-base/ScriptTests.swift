import Foundation
import Testing

@testable import BitcoinBase

struct ScriptTests {
    /// It is evaluated as if there was a crediting coinbase transaction with two 0 pushes as scriptSig, and one output of 0 satoshi and given scriptPubKey, followed by a spending transaction which spends this output as only input (and correct prevout hash), using the given scriptSig. All nLockTimes are 0, all nSequences are max.
    @Test(
        "Script test vectors",
        arguments: [
            // Format is: ([wit..., amount]?, scriptSig, scriptPubKey, flags, expected_scripterror, ... comments)
            TestVector(
                .empty, [Script.Operation.depth, .zero, .equal], [.strictEncoding, .payToScriptHash], true, [],
                "Test the test: we should have an empty stack after scriptSig evaluation"),
            // Some missing _test the test_ tests involving spaces in data which are not applicable here.
            .init(
                .init([.constant(1), .constant(2)]), .init([.constant(2), .equalVerify, .constant(1), .equal]),
                [.strictEncoding, .payToScriptHash], true, [], "Similarly whitespace around and between symbols"),
            // Additional missing _test the test_ tests involving spaces in data which are not applicable here.

            // MARK: - Actual script tests.
            .init(.init([.constant(1)]), .empty, [.strictEncoding, .payToScriptHash], true, [], ""),
            .init(
                .init([.pushBytes([0x01, 0x00])]), .empty, [.strictEncoding, .payToScriptHash], true, [],
                "all bytes are significant, not only the last one"),
            .init(
                .init([.pushBytes([0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10])]), .empty,
                [.strictEncoding, .payToScriptHash], true, [], "equals zero when cast to Int64"),

            // Missing tests here.

            // MARK: - Some basic segwit checks
            .init(
                [.init([0x00])], 0, .empty,
                .init([
                    .zero,
                    .pushBytes(
                        [UInt8]([
                            0x20, 0x6e, 0x34, 0x0b, 0x9c, 0xff, 0xb3, 0x7a, 0x98, 0x9c, 0xa5, 0x44, 0xe6, 0xbb, 0x78,
                            0x0a, 0x2c, 0x78, 0x90, 0x1d, 0x3f, 0xb3, 0x37, 0x38, 0x76, 0x85, 0x11, 0xa3, 0x06, 0x17,
                            0xaf, 0xa0, 0x1d,
                        ])),
                ]), [.payToScriptHash, .witness], false, [], "Invalid witness script"),

            .init(
                [.init([0x33 /* or 51 (?) */])], 0, .empty,
                .init([
                    .zero,
                    .pushBytes(
                        [UInt8]([
                            0x20, 0x6e, 0x34, 0x0b, 0x9c, 0xff, 0xb3, 0x7a, 0x98, 0x9c, 0xa5, 0x44, 0xe6, 0xbb, 0x78,
                            0x0a, 0x2c, 0x78, 0x90, 0x1d, 0x3f, 0xb3, 0x37, 0x38, 0x76, 0x85, 0x11, 0xa3, 0x06, 0x17,
                            0xaf, 0xa0, 0x1d,
                        ])),
                ]), [.payToScriptHash, .witness], false, [.witnessProgramWrongLength /* WITNESS_PROGRAM_MISMATCH */],
                "Witness script hash mismatch"),
        ])
    func allVectors(test: TestVector) throws {
        let txCredit = Transaction(
            ins: [
                .init(outpoint: .coinbase, script: .init([Script.Operation.zero, .zero]))
            ],
            outs: [
                .init(value: test.amount, script: test.scriptPubKey)
            ]
        )

        let witness =
            if let witnessElements = test.witness {
                Transaction.Witness(witnessElements)
            } else {
                Transaction.Witness([])
            }

        let txSpend = Transaction(
            ins: [
                .init(outpoint: txCredit.outpoint(0), script: test.scriptSig, witness: witness)
            ],
            outs: [
                .init(value: txCredit.outs[0].value)
            ]
        )
        let prevouts = [txCredit.outs[0]]
        if test.evalTrue {
            #expect(throws: Never.self) { try txSpend.verifyScripts(prevouts: prevouts, config: test.flags) }
        } else {
            let error = #expect(throws: Transaction.ScriptVerificationError.self) {
                try txSpend.verifyScripts(prevouts: prevouts, config: test.flags)
            }
            if let expected = test.expectedErrors.first {
                #expect(error == .scriptFailure(input: 0, error: expected))
            }
        }
    }

    struct TestVector {
        init(
            _ scriptSig: Script,
            _ scriptPubKey: Script,
            _ flags: ScriptConfig,
            _ evalTrue: Bool,
            _ expectedErrors: [ScriptError],
            _ comments: String
        ) {
            self.init(
                .none,
                0,
                scriptSig,
                scriptPubKey,
                flags,
                evalTrue,
                expectedErrors,
                comments
            )
        }

        init(
            _ witness: [[UInt8]]?,
            _ amount: Amount,
            _ scriptSig: Script,
            _ scriptPubKey: Script,
            _ flags: ScriptConfig,
            _ evalTrue: Bool,
            _ expectedErrors: [ScriptError],
            _ comments: String
        ) {
            self.witness = witness
            self.amount = amount
            self.scriptSig = scriptSig
            self.scriptPubKey = scriptPubKey
            self.flags = flags
            self.evalTrue = evalTrue
            self.expectedErrors = expectedErrors
            self.comments = comments
        }

        let witness: [[UInt8]]?
        let amount: Amount
        let scriptSig: Script
        let scriptPubKey: Script
        let flags: ScriptConfig
        let evalTrue: Bool
        let expectedErrors: [ScriptError]
        let comments: String
    }
}
