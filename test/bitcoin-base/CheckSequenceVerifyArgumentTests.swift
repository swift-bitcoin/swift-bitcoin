import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// Bug 1 of the consensus review (GHSA-rp3f-p4vj-76xc): `OP_CHECKSEQUENCEVERIFY` rejected 5-byte arguments
/// above `0x1_8000_0000`. Bitcoin Core accepts any non-negative argument of up to 5 bytes; there is no upper
/// bound. A value that doesn't fit the sequence field is truncated to it, so only its disable, type and mask
/// bits count (BIP112).
struct CheckSequenceVerifyArgumentTests {
    /// Runs a script against a transaction with the given version and input sequence.
    private func run(
        _ ops: [Script.Operation], txVersion: Transaction.Version,
        txSequence: Transaction.Input.Sequence = .initial
    ) throws(ScriptError) {
        let input = Transaction.Input(outpoint: .coinbase, sequence: txSequence)
        let tx = Transaction(version: txVersion, locktime: .disabled, ins: [input], outs: [])
        var runtime = ScriptRuntime(.standard, tx: tx, input: 0, prevouts: [])
        try runtime.run(Script(ops), stack: [])
    }

    /// Arguments above the old bound: bit 31 clear with a masked value of zero, and bit 31 set, which is a
    /// no-op.
    @Test(
        "CSV accepts 5-byte arguments above 0x1_8000_0000",
        arguments: [
            [UInt8]([0x00, 0x00, 0x00, 0x00, 0x02]), // 0x02_0000_0000: bit 31 clear, masked value 0.
            [UInt8]([0x01, 0x00, 0x00, 0x80, 0x01]), // 0x01_8000_0001: bit 31 set, a no-op.
            [UInt8]([0xff, 0xff, 0xff, 0xff, 0x01]), // 0x01_ffff_ffff: bit 31 set, a no-op.
        ])
    func csvLargeArgument(_ argument: [UInt8]) throws {
        try run([.pushBytes(argument), .checkSequenceVerify], txVersion: .v2)
    }

    /// The 5-byte and non-negative limits still apply. A 6-byte push fails the script number parse; a negative
    /// one fails the lock time argument check.
    @Test(
        "CSV still rejects 6-byte and negative arguments",
        arguments: [
            ([UInt8]([0x01, 0x00, 0x00, 0x00, 0x00, 0x00]), ScriptError.numberOverflow), // Six bytes.
            ([UInt8]([0xff, 0xff, 0xff, 0xff, 0x81]), ScriptError.invalidSequenceArgument), // -0x01_ffff_ffff.
        ])
    func csvInvalidArgument(_ argument: [UInt8], expectedError: ScriptError) {
        #expect(throws: expectedError) {
            try run([.pushBytes(argument), .checkSequenceVerify], txVersion: .v2)
        }
    }

    /// A non-disabled argument requires transaction version 2 or higher, as in Bitcoin Core: versions 0 and 1
    /// both fail. (A bit-31-set argument is a no-op and never reaches the version check.)
    @Test("CSV requires transaction version 2 or higher", arguments: [Transaction.Version.v0, .v1])
    func csvMinimumTxVersion(_ version: Transaction.Version) {
        #expect(throws: ScriptError.minimumTxVersionRequired) {
            // 0x0100: bit 31 clear, a 256-block relative lock time.
            try run([.pushBytes([0x00, 0x01]), .checkSequenceVerify], txVersion: version)
        }
    }
}
