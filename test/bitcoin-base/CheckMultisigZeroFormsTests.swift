import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// Bug 2 of the consensus review (GHSA-rp3f-p4vj-76xc): `OP_CHECKMULTISIG` was reported to reject 0-of-0 and
/// 0-of-1. Bitcoin Core checks the stack step by step as it reads the key count, the keys, the signature
/// count, the signatures and the dummy: 0-of-0 needs three items and 0-of-1 needs four, and both succeed.
/// The current source already does the step-by-step checks, so these are regression tests.
struct CheckMultisigZeroFormsTests {
    @Test("CHECKMULTISIG accepts 0-of-0 and 0-of-1")
    func multisigZeroForms() throws {
        // 0-of-0: dummy, signature count, key count.
        var zeroOfZeroStack = [[UInt8]]()
        try Script([.zero, .zero, .zero, .checkMultisig]).run(&zeroOfZeroStack)
        #expect(zeroOfZeroStack == [ScriptNumber.one.data])

        // 0-of-1: dummy, signature count, key, key count.
        let key = [UInt8](repeating: 0x02, count: 33)
        var zeroOfOneStack = [[UInt8]]()
        try Script([.zero, .zero, .pushBytes(key), .constant(1), .checkMultisig]).run(&zeroOfOneStack)
        #expect(zeroOfOneStack == [ScriptNumber.one.data])
    }
}
