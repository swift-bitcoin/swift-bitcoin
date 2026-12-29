import BitcoinBase
import Foundation
import Testing

struct OpIfTests {
    @Test("If branch")
    func ifBranch() throws {
        // If branch
        //var script = Script([.constant(1), .if, .constant(2), .else, .constant(3), .endIf]
        var script = Script([.constant(1), .if, .constant(2), .endIf])
        var stack = [[UInt8]]()
        try script.run(&stack)
        #expect(stack == [[UInt8]([2])])

        // If branch (not activated)
        script = [.zero, .if, .constant(2), .endIf]
        stack = []
        try script.run(&stack)
        #expect(stack == [])
    }

    @Test("Not If")
    func notIf() throws {
        // Not-if (activated)
        var script = Script([.zero, .notIf, .constant(2), .endIf])
        var stack = [[UInt8]]()
        try script.run(&stack)
        #expect(stack == [[UInt8]([2])])

        // Not-if (not activated)
        script = [.constant(1), .notIf, .constant(2), .endIf]
        stack = []
        try script.run(&stack)
        #expect(stack == [])
    }

    @Test("If Else")
    func ifElse() throws {
        // If branch
        //var script = Script([.constant(1), .if, .constant(2), .else, .constant(3), .endIf]
        var script = Script([.constant(1), .if, .constant(2), .else, .constant(3), .endIf])
        var stack = [[UInt8]]()
        try script.run(&stack)
        #expect(stack == [[UInt8]([2])])

        // If branch (not activated), else branch (activated)
        script = [.zero, .if, .constant(2), .else, .constant(3), .endIf]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([3])])

        // Not-If branch (activated), else branch (not activated)
        script = [.zero, .notIf, .constant(2), .else, .constant(3), .endIf]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([2])])

        // Not-If branch (not activated), else branch (activated)
        script = [.constant(1), .notIf, .constant(2), .else, .constant(3), .endIf]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([3])])
    }

    @Test("Nested If")
    func nestedIf() throws {
        // If branch
        var script = Script([.constant(1), .if, .constant(1), .if, .constant(2), .endIf, .endIf])
        var stack = [[UInt8]]()
        try script.run(&stack)
        #expect(stack == [[UInt8]([2])])

        // 2 level nesting
        script = [.constant(1), .if, .constant(1), .if, .constant(1), .if, .constant(2), .endIf, .endIf, .endIf]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([2])])
    }

    @Test("Nested Else")
    func nestedElse() throws {
        // Inner else
        var script = Script([.constant(1), .if, .zero, .if, .constant(2), .else, .constant(3), .endIf, .endIf])
        var stack = [[UInt8]]()
        try script.run(&stack)
        #expect(stack == [[UInt8]([3])])

        // 2 level nesting, inner else
        script = [
            .constant(1), .if, .constant(1), .if, .zero, .if, .constant(2), .else, .constant(3), .endIf, .endIf, .endIf,
        ]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([3])])

        // 1 level nesting, outer else
        script = [.zero, .if, .constant(1), .if, .constant(2), .endIf, .else, .constant(3), .endIf]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([3])])

        // 2 level nesting, outer else
        script = [
            .zero, .if, .constant(1), .if, .constant(1), .if, .constant(2), .endIf, .endIf, .else, .constant(3), .endIf,
        ]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([3])])

        // 2 level nesting, middle else
        script = [
            .constant(1), .if, .zero, .if, .constant(1), .if, .constant(2), .endIf, .else, .constant(3), .endIf, .endIf,
        ]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([3])])

        // 2 level nesting, alternate 1
        script = [
            .zero, .if, .constant(1), .if, .constant(1), .if, .constant(2), .else, .constant(3), .endIf, .else,
            .constant(4), .endIf, .else, .constant(5), .endIf,
        ]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([5])])

        // alternate 2
        script = [
            .constant(1), .if, .zero, .if, .constant(1), .if, .constant(2), .else, .constant(3), .endIf, .else,
            .constant(4), .endIf, .else, .constant(5), .endIf,
        ]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([4])])

        // alternate 2
        script = [
            .constant(1), .if, .constant(1), .if, .zero, .if, .constant(2), .else, .constant(3), .endIf, .else,
            .constant(4), .endIf, .else, .constant(5), .endIf,
        ]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([3])])
    }

    @Test("Analog to block 43728, tx 1 script") func nestedElse_block43728_tx1() throws {
        let script: Script = [
            .zero,
            .if,
            .constant(2),
            .else,
            .zero,
            .if,
            .constant(3),
            .else,
            .constant(4),
            .endIf,
            .endIf,
        ]
        var stack = [[UInt8]]()
        try script.run(&stack)
        #expect(stack == [[UInt8]([4])])
    }

    @Test("Empty Branched")
    func emptyBranches() throws {
        // Empty if branch
        var script = Script([.constant(1), .if, .else, .constant(3), .endIf])
        var stack = [[UInt8]]()
        try script.run(&stack)
        #expect(stack == [])

        // Empty if branch (negative)
        script = [.zero, .if, .else, .constant(3), .endIf]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([3])])

        // Empty else branch (activated)
        script = [.zero, .if, .constant(2), .else, .endIf]
        stack = []
        try script.run(&stack)
        #expect(stack == [])

        // Empty else branch (not activated)
        script = [.constant(1), .if, .constant(2), .else, .endIf]
        stack = []
        try script.run(&stack)
        #expect(stack == [[UInt8]([2])])

        // Empty branches
        script = [.constant(1), .if, .else, .endIf]
        stack = []
        try script.run(&stack)
        #expect(stack == [])

        // Empty branches (negative)
        script = [.zero, .if, .else, .endIf]
        stack = []
        try script.run(&stack)
        #expect(stack == [])
    }

    @Test("Minimal If")
    func minimalif() throws {
        // True-ish value
        var script = Script([.constant(2), .if, .constant(2), .else, .constant(3), .endIf])
        var stack = [[UInt8]]()
        #expect(throws: (any Error).self) { try script.run(&stack, sigVersion: .witnessV0) }

        // Falsish value
        script = .init([.pushBytes([0]), .if, .constant(2), .else, .constant(3), .endIf])
        stack = []
        #expect(throws: (any Error).self) { try script.run(&stack, sigVersion: .witnessV0) }

        // Falsish value not-if
        script = .init([.pushBytes([0]), .notIf, .constant(2), .else, .constant(3), .endIf])
        stack = []
        #expect(throws: (any Error).self) { try script.run(&stack, sigVersion: .witnessV0) }

        // true-ish value not-if
        script = .init([.constant(2), .notIf, .constant(2), .else, .constant(3), .endIf])
        stack = []
        #expect(throws: (any Error).self) { try script.run(&stack, sigVersion: .witnessV0) }
    }

    @Test("VerIf")
    func verIf() throws {
        var script = Script([.constant(1), .if, .verIf, .else, .constant(2), .endIf])
        var stack = [[UInt8]]()
        #expect(throws: (any Error).self) { try script.run(&stack) }

        script = [.constant(1), .if, .constant(2), .else, .verIf, .endIf]
        stack = []
        #expect(throws: (any Error).self) { try script.run(&stack) }

        script = [.zero, .if, .verIf, .else, .constant(2), .endIf]
        stack = []
        #expect(throws: (any Error).self) { try script.run(&stack) }
    }

    @Test("If + Op Success")
    func opSuccess() throws {
        var script = Script([.constant(1), .if, .constant(2), .else, .success(80)])
        var stack = [[UInt8]]()
        try script.runV1(&stack)

        script = .init([.constant(1), .if, .success(80), .else, .constant(2), .endIf])
        stack = []
        try script.runV1(&stack)
    }

    @Test("Malformed If")
    func malformedIf() throws {
        // Missing endif
        var script = Script([.constant(1), .if, .constant(1), .if, .constant(2), .endIf])
        var stack = [[UInt8]]()
        #expect(throws: (any Error).self) { try script.run(&stack) }

        // Too many endifs
        script = [.constant(1), .if, .constant(2), .endIf, .endIf]
        stack = []
        #expect(throws: (any Error).self) { try script.run(&stack) }

        script = [.zero, .if, .constant(2), .endIf, .endIf]
        stack = []
        #expect(throws: (any Error).self) { try script.run(&stack) }

        // Multiple else's are valid — each one inverts the branch again, as in Bitcoin Core: "Multiple ELSE's
        // are valid and execution inverts on each ELSE encountered."
        script = [.constant(1), .if, .constant(2), .else, .constant(3), .else, .constant(4), .endIf]
        stack = []
        try script.run(&stack)
        // IF(1) runs, the first ELSE stops, the second ELSE runs again: 2 and 4.
        #expect(stack == .withConstants([2, 4]))

        // (else branch evaluated)
        script = [.zero, .if, .constant(2), .else, .constant(3), .else, .constant(4), .endIf]
        stack = []
        try script.run(&stack)
        // IF(0) skips, the first ELSE runs, the second ELSE stops: only 3.
        #expect(stack == .withConstants([3]))

        // interlaced
        script = [
            .constant(1),
            .if,
            .constant(1),
            .if,
            .constant(2),
            .else,
            .constant(3),
            .else,
            .constant(4),
            .endIf,
            .endIf,
        ]
        stack = []
        try script.run(&stack)
        // The inner IF(1) runs, its ELSEs toggle: 2 and 4.
        #expect(stack == .withConstants([2, 4]))

        script = [
            .zero, .if, .constant(1), .if, .constant(2), .else, .constant(3), .else, .constant(4), .endIf, .endIf,
        ]
        stack = []
        try script.run(&stack)
        // The outer IF(0) keeps the whole inner branch from running.
        #expect(stack == [])

        script = [
            .constant(1), .if, .zero, .if, .constant(2), .else, .constant(3), .else, .constant(4), .endIf, .endIf,
        ]
        stack = []
        try script.run(&stack)
        // The inner IF(0) skips, its first ELSE runs: only 3.
        #expect(stack == .withConstants([3]))
    }
}
