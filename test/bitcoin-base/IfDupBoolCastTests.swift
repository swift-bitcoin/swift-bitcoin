import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// Bug 3 of the consensus review (GHSA-rp3f-p4vj-76xc): `OP_IFDUP` duplicated any non-empty item, using
/// emptiness instead of the boolean value. Bitcoin Core casts to a boolean: non-empty encodings of zero —
/// `0x00` and negative zero `0x80` — are false and are not duplicated.
struct IfDupBoolCastTests {
    @Test(
        "IFDUP doesn't duplicate non-empty false values",
        arguments: [
            [UInt8]([0x00]), // A zero byte.
            [UInt8]([0x80]), // Negative zero.
            [UInt8]([0x00, 0x00]), // Two zero bytes.
        ])
    func ifDupNonEmptyFalse(_ stackItem: [UInt8]) throws {
        var stack = [stackItem]
        try Script([.ifDup, .depth, .constant(1), .equal]).run(&stack)
        #expect(stack == [stackItem, ScriptNumber.one.data])
    }

    @Test("IFDUP duplicates true values")
    func ifDupTrue() throws {
        var stack: [[UInt8]] = .withConstants([1])
        try Script([.ifDup]).run(&stack)
        #expect(stack == .withConstants([1, 1]))
    }
}
