import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinMiniscript

struct Parser {
    @Test func ast() throws {
        let ast = try #require(try ASTNode("a:b:c:def(1)"))
        #expect(ast.description == "abc:def(1)")
    }

    @Test func mixedTimeHeightInOrIsAllowed() throws {
        // Different `or` branches may use different timelock kinds.
        #expect(try Miniscript("or_i(older(1),older(4259839))").properties.k)
        #expect(try Miniscript("or_i(after(1),older(4259839))").properties.k)
    }

    @Test func mixedTimeHeightInAnd() throws {
        #expect(try !Miniscript("and_v(v:older(1),older(4259839))").properties.k)
        // Absolute locks mixed in `and_b`, nested under an `or`.
        #expect(try !Miniscript("or_i(0,and_b(after(1),a:after(500000000)))").properties.k)
        // `andor(X,Y,Z)`: X and Y are combined, Z is the alternative.
        #expect(try !Miniscript("andor(ln:after(1),after(500000000),0)").properties.k)
        #expect(try Miniscript("andor(ln:after(1),0,after(500000000))").properties.k)
    }

    @Test func mixedTimeHeightInThresh() throws {
        let k1 = SecretKey().publicKey.compressedData!.hex
        let subs = "pk(\(k1)),s:pk(\(k1)),sln:older(1),sln:older(4194305)"
        #expect(try Miniscript("thresh(1,\(subs))").properties.k)
        #expect(try !Miniscript("thresh(2,\(subs))").properties.k)
    }

    @Test func orIRequiresMatchingTypes() throws {
        let k1 = SecretKey().publicKey.compressedData!.hex
        #expect(throws: ParseError.invalidFragmentArgumentType) {
            try Miniscript("or_i(pk(\(k1)),pk_k(\(k1)))")
        }
        #expect(throws: ParseError.invalidFragmentArgumentType) {
            try Miniscript("or_i(pk_k(\(k1)),v:pk(\(k1)))")
        }
        #expect(try #require(try ASTNode("or_i(pk_k(\(k1)),pk_k(\(k1)))")).desugared.properties(in: .p2wsh).type == .K)
        #expect(try Miniscript("c:or_i(pk_k(\(k1)),pk_k(\(k1)))").properties.type == .B)
    }

    @Test func multiA() throws {
        let hex = (0..<3).map { _ in SecretKey().publicKey.xOnlyData.hex }
        let miniscript = try Miniscript("multi_a(2,\(hex.joined(separator: ",")))", context: .tapscript)
        let expected = "\(hex[0]) OP_CHECKSIG \(hex[1]) OP_CHECKSIGADD \(hex[2]) OP_CHECKSIGADD 2 OP_NUMEQUAL"
        #expect(Script(miniscript.compiled).asm() == expected)
    }

    @Test func multiAboveSixteen() throws {
        let hex = (0..<20).map { _ in SecretKey().publicKey.compressedData!.hex }
        let ops = try Miniscript("multi(17,\(hex.joined(separator: ",")))").compiled
        #expect(ops.first == .encodeMinimally(17))
        #expect(ops.first != .constant(17))
        #expect(ops[ops.count - 2] == .encodeMinimally(20))
        let asm = Script(ops).asm()
        #expect(asm.hasPrefix("17 "))
        #expect(asm.hasSuffix(" 20 OP_CHECKMULTISIG"))
    }

    @Test func multiArgumentRanges() throws {
        let hex = (0..<21).map { _ in SecretKey().publicKey.compressedData!.hex }
        #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("multi(0,\(hex[0]))") }
        #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("multi(2,\(hex[0]))") }
        #expect(throws: ParseError.invalidArgumentValue) {
            try Miniscript("multi(1,\(hex.joined(separator: ",")))")
        }
        #expect(try Miniscript("multi(1,\(hex.dropLast().joined(separator: ",")))").properties.type == .B)
        #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("thresh(0,pk(\(hex[0])))") }
    }

    let keyHex = SecretKey().publicKey.compressedData!.hex

    func mods(_ source: String) throws -> Set<TypeModifier> {
        try #require(try ASTNode(source)).desugared.properties(in: .p2wsh).mods
    }

    @Test func tWrapperIsNotDissatisfiable() throws {
        // t:X = and_v(X,1) and and_v never has `d`.
        #expect(try mods("t:v:pk(\(keyHex))") == [.o, .n, .u, .s, .f])
        #expect(try mods("and_v(v:pk(\(keyHex)),1)") == [.o, .n, .u, .s, .f])
    }

    @Test func dWrapperIsNotUnitInP2WSH() throws {
        // d:X has `u` only in Tapscript.
        #expect(try mods("dv:older(1)") == [.o, .n, .d, .e])
        // So it cannot be the `X` of `andor`, which requires `Bdu`.
        #expect(throws: ParseError.invalidFragmentArgumentType) {
            try Miniscript("andor(dv:older(1),pk(\(keyHex)),pk(\(keyHex)))")
        }
    }

    @Test(arguments: ["older", "after"]) func timelockRange(_ fragment: String) throws {
        // On wasm32 `Int` is 32-bit: the over-range extreme 0x8000_0000 can't be expressed as `Int`.
        #if !arch(wasm32)
            for n in [0, 0x8000_0000, -1] {
                #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("\(fragment)(\(n))") }
            }
        #else
            for n in [0, -1] {
                #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("\(fragment)(\(n))") }
            }
        #endif
        for n in [1, 0x7fff_ffff] {
            #expect(try Miniscript("\(fragment)(\(n))").properties.type == .B)
        }
        #expect(throws: ParseError.wrongArgumentCount(fragment: fragment)) { try Miniscript("\(fragment)(1,2)") }
    }

    @Test func timelockKinds() throws {
        // older: bit 22 (0x400000) selects time; the low bits alone don't decide it.
        #expect(try !Miniscript("and_v(v:older(65536),older(4194304))").properties.k)
        #expect(try Miniscript("and_v(v:older(65536),older(1))").properties.k)
        #expect(try !Miniscript("and_v(v:older(4194305),older(65535))").properties.k)
        // after: 500000000 and above is time.
        #expect(try !Miniscript("and_v(v:after(499999999),after(500000000))").properties.k)
        #expect(try Miniscript("and_v(v:after(500000000),after(2147483647))").properties.k)
        // Relative and absolute locks may always be combined.
        #expect(try Miniscript("and_v(v:after(500000000),older(1))").properties.k)
    }

    @Test func topLevelMustBeB() throws {
        for source in ["sc:pk_k(\(keyHex))", "v:pk(\(keyHex))", "pk_k(\(keyHex))", "abc"] {
            #expect(throws: ParseError.invalidTopLevelType) { try Miniscript(source) }
        }
        // The same `W` expression is fine below the top level.
        let w = try #require(try ASTNode("sc:pk_k(\(keyHex))")).desugared.properties(in: .p2wsh)
        #expect(w.type == .W)
        #expect(w.mods == [.d, .u, .s, .e])
    }

    @Test func malformedInputThrows() throws {
        #expect(throws: ParseError.wrongArgumentCount(fragment: "pk")) { try Miniscript("pk(\(keyHex),\(keyHex))") }
        #expect(throws: ParseError.wrongArgumentCount(fragment: "pkh")) { try Miniscript("pkh(\(keyHex),1)") }
        #expect(throws: ParseError.wrongArgumentCount(fragment: "and_n")) { try Miniscript("and_n(pk(\(keyHex)))") }
        #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("pkh(zz)") }
        #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("pk(zz)") }
    }

    @Test func malformedSource() throws {
        let key = SanityTests.source("K1", .p2wsh)
        #expect(throws: ParseError.emptyExpression) { try Miniscript("") }
        #expect(throws: ParseError.unrecognizedSymbol) { try Miniscript(")") }
        // Expressions must be separated by commas, and nothing may follow the top-level expression.
        #expect(throws: ParseError.invalidFragmentArguments) { try Miniscript("and_v(v:pk(\(key)) pk(\(key)))") }
        #expect(throws: ParseError.unrecognizedSymbolsAtEnd) { try Miniscript("pk(\(key)))") }
        #expect(throws: ParseError.unrecognizedSymbolsAtEnd) { try Miniscript("pk(\(key))pk(\(key))") }
    }

    /// A satisfier that only implements what it has gets the defaults for the rest: nothing available.
    @Test func satisfierDefaults() throws {
        struct OnlySignatures: MiniscriptSatisfier {
            let key: PublicKey
            func signature(for key: PublicKey, in context: Miniscript.Context) -> Availability<[UInt8]> {
                key == self.key ? .available([1]) : .unavailable
            }
        }
        let keys = SanityTests.keys
        let source =
            "or_d(pk(\(keys[1].compressedData!.hex)),and_v(v:sha256(\(String(repeating: "ab", count: 32))),after(1)))"
        let miniscript = try Miniscript(source)
        #expect(try miniscript.satisfaction(using: OnlySignatures(key: keys[1])).witness == [[1]])
        #expect(throws: SatisfactionError.unavailable) {
            try miniscript.satisfaction(using: OnlySignatures(key: keys[2]))
        }
        #expect(Script(miniscript) == Script(miniscript.compiled))
    }
}
