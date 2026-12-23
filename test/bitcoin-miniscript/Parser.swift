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
        let exp = P2WSH.miniscript(OrI(Older(1), Older(0x0040_ffff)))
        let miniscript = try Miniscript(exp.description)
        #expect(miniscript.evaluated == exp.compiled)
        #expect(miniscript.properties.k)
    }

    @Test func mixedTimeHeightInAnd() throws {
        let exp = P2WSH.miniscript(AndV(V∶Older(1), Older(0x0040_ffff)))
        let miniscript = try Miniscript(exp.description)
        #expect(miniscript.evaluated == exp.compiled)
        #expect(!miniscript.properties.k)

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
        let keys = (0..<3).map { _ in SecretKey().publicKey }
        let hex = keys.map(\.xOnlyData.hex)
        let exp = MultiA(2, keys[0], keys[1], keys[2])
        let expected = "\(hex[0]) OP_CHECKSIG \(hex[1]) OP_CHECKSIGADD \(hex[2]) OP_CHECKSIGADD 2 OP_NUMEQUAL"
        #expect(Script(exp.compiled).asm() == expected)
        let miniscript = try Miniscript(exp.description, context: .tapscript)
        #expect(miniscript.evaluated == exp.compiled)
        #expect(Script(miniscript.evaluated).asm() == expected)
    }

    @Test func multiAboveSixteen() throws {
        let k = (0..<20).map { _ in SecretKey().publicKey }
        let exp = Multi(
            17, k[0], k[1], k[2], k[3], k[4], k[5], k[6], k[7], k[8], k[9], k[10], k[11], k[12], k[13], k[14], k[15],
            k[16], k[17], k[18], k[19])
        #expect(exp.compiled.first == .encodeMinimally(17))
        #expect(exp.compiled.first != .constant(17))
        #expect(exp.compiled[exp.compiled.count - 2] == .encodeMinimally(20))
        let asm = Script(exp.compiled).asm()
        #expect(asm.hasPrefix("17 "))
        #expect(asm.hasSuffix(" 20 OP_CHECKMULTISIG"))
        let miniscript = try Miniscript(exp.description)
        #expect(miniscript.evaluated == exp.compiled)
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

    @Test func mixedTimeHeightValid() throws {
        let exp = P2WSH.miniscript(OrI(After(1), Older(0x0040_ffff)))
        let miniscript = try Miniscript(exp.description)
        #expect(miniscript.evaluated == exp.compiled)
        #expect(miniscript.properties.k)
    }

    let keyHex = SecretKey().publicKey.compressedData!.hex

    func mods(_ source: String) throws -> Set<TypeModifier> {
        try #require(try ASTNode(source)).desugared.properties(in: .p2wsh).mods
    }

    @Test func tWrapperIsNotDissatisfiable() throws {
        // t:X = and_v(X,1) and and_v never has `d`.
        #expect(try mods("t:v:pk(\(keyHex))") == [.o, .n, .u, .s, .f])
        #expect(try mods("and_v(v:pk(\(keyHex)),1)") == [.o, .n, .u, .s, .f])

        // The DSL agrees.
        let t: Any = P2WSH.miniscript(T∶V∶PK(SecretKey().publicKey))
        #expect(!(t is any ModD))
        #expect(t is any ModO & ModN & ModU)
    }

    @Test func dWrapperIsNotUnitInP2WSH() throws {
        // d:X has `u` only in Tapscript.
        #expect(try mods("dv:older(1)") == [.o, .n, .d, .e])
        let d: Any = P2WSH.miniscript(D∶V∶Older(1))
        #expect(!(d is any ModU))
        #expect(d is any ModO & ModN & ModD)
        // So it cannot be the `X` of `andor`, which requires `Bdu`.
        #expect(throws: ParseError.invalidFragmentArgumentType) {
            try Miniscript("andor(dv:older(1),pk(\(keyHex)),pk(\(keyHex)))")
        }
    }

    @Test(arguments: ["older", "after"]) func timelockRange(_ fragment: String) throws {
        for n in [0, 0x8000_0000, -1] {
            #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("\(fragment)(\(n))") }
        }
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
        let source = "or_d(pk(\(keys[1].compressedData!.hex)),and_v(v:sha256(\(String(repeating: "ab", count: 32))),after(1)))"
        let miniscript = try Miniscript(source)
        #expect(try miniscript.satisfaction(using: OnlySignatures(key: keys[1])).witness == [[1]])
        #expect(throws: SatisfactionError.unavailable) { try miniscript.satisfaction(using: OnlySignatures(key: keys[2])) }
        #expect(Script(miniscript) == Script(miniscript.evaluated))
        let exp = P2WSH.miniscript(PK(keys[1]))
        #expect(Script(exp) == Script(exp.compiled))
    }
}
