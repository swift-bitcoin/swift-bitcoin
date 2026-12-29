import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// The review's appendix item: witness program detection accepted script sizes 3 to 41 where Bitcoin Core's
/// `WitnessVersionProgram` requires 4 to 42 — the version opcode, a length byte, and a program of 2 to 40
/// bytes. A 3-byte script was wrongly treated as a witness program, and 42-byte ones were not.
struct WitnessProgramSizeTests {
    @Test("Witness program scripts are 4 to 42 bytes")
    func witnessProgramBounds() throws {
        // 3 bytes: too short — not a witness program.
        let tooShort = try Script([0x00, 0x01, 0xab])
        #expect(!tooShort.isSegwit)

        // 4 bytes: the smallest witness program, `OP_0 <2 bytes>`.
        let smallest = try Script([0x00, 0x02, 0xab, 0xcd])
        #expect(smallest.isSegwit)

        // 41 bytes: `OP_0 <39 bytes>`.
        let at41 = try Script([0x00, 39] + [UInt8](repeating: 0xab, count: 39))
        #expect(at41.isSegwit)

        // 42 bytes: the largest, `OP_1 <40 bytes>`.
        let at42 = try Script([0x51, 40] + [UInt8](repeating: 0xab, count: 40))
        #expect(at42.isSegwit)
        #expect(at42.witnessVersionProgram?.version == 1)
        #expect(at42.witnessVersionProgram?.program.count == 40)

        // 43 bytes: too long.
        let tooLong = try Script([0x00, 41] + [UInt8](repeating: 0xab, count: 41))
        #expect(!tooLong.isSegwit)
    }

    /// A 42-byte `OP_1 <40 bytes>` output is a witness program, so spending it with a non-empty scriptSig fails
    /// as witness malleation — it used to run as a legacy script and could pass.
    @Test("A 42-byte version 1 witness program spends as segwit")
    func size42SpendsAsSegwit() throws {
        let program = [UInt8](repeating: 0xab, count: 40)
        let prevoutScript = try Script([0x51, 40] + program)
        let tx = Transaction(
            ins: [.init(outpoint: .coinbase, script: Script([.constant(1)]))], outs: [])
        // Without the clean-stack policy rule, the legacy path would leave two true items and pass.
        #expect(throws: Transaction.ScriptVerificationError.self) {
            try tx.verifyScripts(prevouts: [TransactionOutput(value: 1, script: prevoutScript)], config: [.witness])
        }
    }
}
