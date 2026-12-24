import BitcoinBase
import BitcoinCrypto
import Crypto
import Testing

@testable import BitcoinMiniscript
@testable import BitcoinMiniscriptBuilder

/// P2WSH and Tapscript differences in the Miniscript specification.
struct ContextTests {
    let key = SecretKey().publicKey
    var compressedHex: String { key.compressedData!.hex }
    var xOnlyHex: String { key.xOnlyData.hex }

    @Test func keysAreXOnlyInTapscript() throws {
        let tap = Tapscript.PK(key)
        #expect(tap.description == "pk(\(xOnlyHex))")
        #expect(tap.compiled == [.pushBytes(Array(key.xOnlyData)), .checkSig])
        #expect(try Miniscript(tap.description, context: .tapscript).compiled == tap.compiled)

        let wsh = P2WSH.PK(key)
        #expect(wsh.description == "pk(\(compressedHex))")
        #expect(wsh.compiled == [.pushBytes(key.compressedData!), .checkSig])
        #expect(try Miniscript(wsh.description).compiled == wsh.compiled)
    }

    @Test func pkhHashesTheContextKey() throws {
        let hash = [UInt8](Hash160.hash(data: Array(key.xOnlyData)))
        let tap = Tapscript.PKH(key)
        #expect(tap.compiled == [.dup, .hash160, .pushBytes(hash), .equalVerify, .checkSig])
        #expect(try Miniscript(tap.description, context: .tapscript).compiled == tap.compiled)
    }

    @Test func keyEncodingMustMatchContext() {
        #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("pk(\(compressedHex))", context: .tapscript) }
        #expect(throws: ParseError.invalidArgumentValue) { try Miniscript("pk(\(xOnlyHex))") }
        #expect(throws: ParseError.invalidArgumentValue) {
            try Miniscript("multi_a(1,\(compressedHex))", context: .tapscript)
        }
    }

    @Test func multiIsP2WSHOnlyAndMultiAIsTapscriptOnly() throws {
        #expect(throws: ParseError.invalidContext(fragment: "multi")) {
            try Miniscript("multi(1,\(xOnlyHex))", context: .tapscript)
        }
        #expect(throws: ParseError.invalidContext(fragment: "multi_a")) {
            try Miniscript("multi_a(1,\(compressedHex))")
        }
        #expect(try Miniscript("multi(1,\(compressedHex))").properties.type == .B)
        #expect(try Miniscript("multi_a(1,\(xOnlyHex))", context: .tapscript).properties.type == .B)
        // The DSL fixes the context of each.
        #expect(Multi(1, key).context == .p2wsh)
        #expect(MultiA(1, key).context == .tapscript)
    }

    @Test func dWrapperIsUnitOnlyInTapscript() throws {
        let tapMods = try #require(try ASTNode("dv:older(1)")).desugared.properties(in: .tapscript).mods
        #expect(tapMods == [.o, .n, .d, .u, .e])
        let tap: Any = Tapscript.miniscript(D ∶ V ∶ Older(1))
        #expect(tap is any ModU)
        let wsh: Any = P2WSH.miniscript(D ∶ V ∶ Older(1))
        #expect(!(wsh is any ModU))

        // So it is a valid first argument of `andor` (which requires `Bdu`) only in Tapscript.
        let exp = Tapscript.miniscript(AndOr(D ∶ V ∶ Older(1), PK(key), PK(key)))
        #expect(try Miniscript(exp.description, context: .tapscript).properties == exp.properties)
        #expect(throws: ParseError.invalidFragmentArgumentType) {
            try Miniscript(exp.description.replacing(xOnlyHex, with: compressedHex))
        }
    }

    @Test func contextIsInferredFromOneLeaf() {
        // Only the first leaf names the context.
        let exp = AndV(V ∶ PK<Tapscript>(key), OrD(PK(key), Older(12960)))
        #expect(exp.context == .tapscript)
        #expect(exp.description == "and_v(v:pk(\(xOnlyHex)),or_d(pk(\(xOnlyHex)),older(12960)))")
        let t = Thresh(2, Tapscript.PK(key), S ∶ PK(key), SLN ∶ Older(1))
        #expect(t.context == .tapscript)
    }
}
