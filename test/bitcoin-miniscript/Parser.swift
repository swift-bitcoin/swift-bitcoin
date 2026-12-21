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
        let exp = OrI(Older(1), Older(0x0040_ffff))
        let miniscript = try Miniscript(exp.description)
        #expect(miniscript.evaluated == exp.compiled)
        #expect(miniscript.properties.k)
    }

    @Test func mixedTimeHeightInAnd() throws {
        let exp = AndV(V ¦ Older(1), Older(0x0040_ffff))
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
        let k1 = SecretKey().pubkey.compressedData!.hex
        let subs = "pk(\(k1)),s:pk(\(k1)),sln:older(1),sln:older(4194305)"
        #expect(try Miniscript("thresh(1,\(subs))").properties.k)
        #expect(try !Miniscript("thresh(2,\(subs))").properties.k)
    }

    @Test func orIRequiresMatchingTypes() throws {
        let k1 = SecretKey().pubkey.compressedData!.hex
        #expect(throws: ParseError.invalidFragmentArgumentType) {
            try Miniscript("or_i(pk(\(k1)),pk_k(\(k1)))")
        }
        #expect(throws: ParseError.invalidFragmentArgumentType) {
            try Miniscript("or_i(pk_k(\(k1)),v:pk(\(k1)))")
        }
        #expect(try Miniscript("or_i(pk_k(\(k1)),pk_k(\(k1)))").properties.type == .K)
    }

    @Test func multiA() throws {
        let keys = (0..<3).map { _ in SecretKey().pubkey }
        let hex = keys.map(\.xOnlyData.hex)
        let exp = MultiA(2, keys[0], keys[1], keys[2])
        let expected = "\(hex[0]) OP_CHECKSIG \(hex[1]) OP_CHECKSIGADD \(hex[2]) OP_CHECKSIGADD 2 OP_NUMEQUAL"
        #expect(Script(exp.compiled).asm() == expected)
        let miniscript = try Miniscript(exp.description)
        #expect(miniscript.evaluated == exp.compiled)
        #expect(Script(miniscript.evaluated).asm() == expected)
    }

    @Test func multiAboveSixteen() throws {
        let k = (0..<20).map { _ in SecretKey().pubkey }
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
        let hex = (0..<21).map { _ in SecretKey().pubkey.compressedData!.hex }
        #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("multi(0,\(hex[0]))") }
        #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("multi(2,\(hex[0]))") }
        #expect(throws: ParseError.invalidArgumentValue) {
            try Miniscript("multi(1,\(hex.joined(separator: ",")))")
        }
        #expect(try Miniscript("multi(1,\(hex.dropLast().joined(separator: ",")))").properties.type == .B)
        #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("thresh(0,pk(\(hex[0])))") }
    }

    @Test func mixedTimeHeightValid() throws {
        let exp = OrI(After(1), Older(0x0040_ffff))
        let miniscript = try Miniscript(exp.description)
        #expect(miniscript.evaluated == exp.compiled)
        #expect(miniscript.properties.k)
    }
}
