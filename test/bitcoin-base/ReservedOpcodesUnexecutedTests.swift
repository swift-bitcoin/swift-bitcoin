import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// Bug 4 of the consensus review (GHSA-rp3f-p4vj-76xc): reserved and unknown opcodes failed the script even
/// inside unexecuted branches. In legacy and witness v0 scripts, `OP_RESERVED`, `OP_VER`, `OP_RESERVED1`,
/// `OP_RESERVED2` and the unassigned opcodes only fail the script when executed — never from within an
/// unexecuted branch. The disabled opcodes — `OP_CAT` and friends — fail the script everywhere, as in
/// Bitcoin Core.
struct ReservedOpcodesUnexecutedTests {
    @Test(
        "Reserved and unknown opcodes don't fail unexecuted branches",
        arguments: [
            80 /* OP_RESERVED */, 98 /* OP_VER */, 137 /* OP_RESERVED1 */, 138 /* OP_RESERVED2 */,
            200 /* unassigned */,
        ]
    )
    func reservedOpcodesInUnexecutedBranches(_ opcode: Int) throws {
        var stack = [[UInt8]]()
        try Script([.zero, .if, .success(UInt8(opcode)), .endIf, .constant(1)]).run(&stack)
        #expect(stack == [ScriptNumber.one.data])
    }

    @Test(
        "Disabled opcodes still fail unexecuted branches",
        arguments: [
            126 /* OP_CAT */, 131 /* OP_INVERT */, 141 /* OP_2MUL */, 149 /* OP_MUL */, 153 /* OP_RSHIFT */,
        ]
    )
    func disabledOpcodesInUnexecutedBranches(_ opcode: Int) {
        #expect(throws: ScriptError.self) {
            var stack = [[UInt8]]()
            try Script([.zero, .if, .success(UInt8(opcode)), .endIf, .constant(1)]).run(&stack)
        }
    }

    /// Reserved and unknown opcodes still fail the script when they are executed.
    @Test(
        "Reserved and unknown opcodes fail when executed",
        arguments: [80 /* OP_RESERVED */, 98 /* OP_VER */, 200 /* unassigned */]
    )
    func reservedOpcodesWhenExecuted(_ opcode: Int) {
        #expect(throws: ScriptError.self) {
            var stack = [[UInt8]]()
            try Script([.success(UInt8(opcode))]).run(&stack)
        }
    }
}
