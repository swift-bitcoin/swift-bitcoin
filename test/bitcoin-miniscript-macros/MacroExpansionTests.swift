import BitcoinMiniscriptCore
import SwiftDiagnostics
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacrosGenericTestSupport
import Testing

@testable import BitcoinMiniscriptMacros

struct MacroExpansionTests {
    let macros = ["miniscript": MacroSpec(type: MiniscriptMacro.self)]

    func expand(_ source: String, _ expanded: String, sourceLocation: SourceLocation = #_sourceLocation) {
        assertMacroExpansion(
            source, expandedSource: expanded, macroSpecs: macros,
            failureHandler: { Issue.record("\($0.message)", sourceLocation: sourceLocation) })
    }

    func fails(_ source: String, _ message: String, sourceLocation: SourceLocation = #_sourceLocation) {
        assertMacroExpansion(
            source, expandedSource: source, diagnostics: [DiagnosticSpec(message: message, line: 1, column: 1)],
            macroSpecs: macros, failureHandler: { Issue.record("\($0.message)", sourceLocation: sourceLocation) })
    }

    @Test func expandsToContextPinnedDSL() {
        expand(
            #"#miniscript("and_v(v:pk(\(key)),older(144))")"#,
            "BitcoinMiniscriptBuilder.P2WSH.miniscript(BitcoinMiniscriptBuilder.AndV(BitcoinMiniscriptBuilder.V_(BitcoinMiniscriptBuilder.PK<BitcoinMiniscriptBuilder.P2WSH>((key))), BitcoinMiniscriptBuilder.Older<BitcoinMiniscriptBuilder.P2WSH>(144)))"
        )
        expand(
            #"#miniscript("pk(\(key))", context: .tapscript)"#,
            "BitcoinMiniscriptBuilder.Tapscript.miniscript(BitcoinMiniscriptBuilder.PK<BitcoinMiniscriptBuilder.Tapscript>((key)))"
        )
    }

    @Test func insertsVerifiedWhereMarkersCantProveAProperty() {
        // and_v(v:pk,0) is `o` by oX·zY, which the DSL's AndV doesn't declare; s: needs `o`.
        expand(
            #"#miniscript("and_b(pk(\(k)),s:and_v(v:pk(\(k)),0))")"#,
            "BitcoinMiniscriptBuilder.P2WSH.miniscript(BitcoinMiniscriptBuilder.AndB(BitcoinMiniscriptBuilder.PK<BitcoinMiniscriptBuilder.P2WSH>((k)), BitcoinMiniscriptBuilder.S_((try! BitcoinMiniscriptBuilder.VerifiedO(BitcoinMiniscriptBuilder.AndV(BitcoinMiniscriptBuilder.V_(BitcoinMiniscriptBuilder.PK<BitcoinMiniscriptBuilder.P2WSH>((k))), BitcoinMiniscriptBuilder.Zero<BitcoinMiniscriptBuilder.P2WSH>()))))))"
        )
        // or_i(older(1),0) is `d` by dZ; or_b needs `d`.
        expand(
            #"#miniscript("or_b(or_i(older(1),0),s:pk(\(k)))")"#,
            "BitcoinMiniscriptBuilder.P2WSH.miniscript(BitcoinMiniscriptBuilder.OrB((try! BitcoinMiniscriptBuilder.VerifiedD(BitcoinMiniscriptBuilder.OrI(BitcoinMiniscriptBuilder.Older<BitcoinMiniscriptBuilder.P2WSH>(1), BitcoinMiniscriptBuilder.Zero<BitcoinMiniscriptBuilder.P2WSH>()))), BitcoinMiniscriptBuilder.S_(BitcoinMiniscriptBuilder.PK<BitcoinMiniscriptBuilder.P2WSH>((k)))))"
        )
    }

    @Test func literalHashesAndKeys() {
        let hash = String(repeating: "ab", count: 20)
        let bytes = Array(repeating: "0xab", count: 20).joined(separator: ", ")
        expand(
            #"#miniscript("hash160(\#(hash))")"#,
            "BitcoinMiniscriptBuilder.P2WSH.miniscript(BitcoinMiniscriptBuilder.Hash160<BitcoinMiniscriptBuilder.P2WSH>([\(bytes)]))"
        )
        let key = "02" + String(repeating: "11", count: 32)
        let keyBytes = (["0x02"] + Array(repeating: "0x11", count: 32)).joined(separator: ", ")
        expand(
            #"#miniscript("pk(\#(key))")"#,
            "BitcoinMiniscriptBuilder.P2WSH.miniscript(BitcoinMiniscriptBuilder.PK<BitcoinMiniscriptBuilder.P2WSH>(BitcoinMiniscriptBuilder.MiniscriptMacroSupport.key([\(keyBytes)], .p2wsh)))"
        )
    }

    func warns(
        _ source: String, _ expanded: String, _ messages: [String], sourceLocation: SourceLocation = #_sourceLocation
    ) {
        assertMacroExpansion(
            source, expandedSource: expanded,
            diagnostics: messages.map { DiagnosticSpec(message: $0, line: 1, column: 13, severity: .warning) },
            macroSpecs: macros, failureHandler: { Issue.record("\($0.message)", sourceLocation: sourceLocation) })
    }

    @Test func sanityWarningsAreOptIn() {
        let pk = "BitcoinMiniscriptBuilder.PK<BitcoinMiniscriptBuilder.P2WSH>"
        let older = "BitcoinMiniscriptBuilder.Older<BitcoinMiniscriptBuilder.P2WSH>(144)"
        warns(
            #"#miniscript("or_i(pk(\(a)),older(144))", checkSanity: true)"#,
            "BitcoinMiniscriptBuilder.P2WSH.miniscript(BitcoinMiniscriptBuilder.OrI(\(pk)((a)), \(older)))",
            ["Not sane: it can be satisfied without a signature"])
        // The same interpolated expression is the same key.
        warns(
            #"#miniscript("and_v(v:pk(\(a)),pk(\(a)))", checkSanity: true)"#,
            "BitcoinMiniscriptBuilder.P2WSH.miniscript(BitcoinMiniscriptBuilder.AndV(BitcoinMiniscriptBuilder.V_(\(pk)((a))), \(pk)((a))))",
            ["Not sane: a key is used more than once"])
        warns(
            #"#miniscript("and_v(v:pk(\(a)),pk(\(b)))", checkSanity: true)"#,
            "BitcoinMiniscriptBuilder.P2WSH.miniscript(BitcoinMiniscriptBuilder.AndV(BitcoinMiniscriptBuilder.V_(\(pk)((a))), \(pk)((b))))",
            [])
        warns(
            #"#miniscript("or_i(pk(\(a)),older(144))")"#,
            "BitcoinMiniscriptBuilder.P2WSH.miniscript(BitcoinMiniscriptBuilder.OrI(\(pk)((a)), \(older)))", [])
    }

    /// The generated DSL types declare only properties the expression has, and every fragment and wrapper generates.
    @Test(arguments: [
        "andor(pk(K),j:pk(K),and_n(pk(K),older(1)))", "t:or_c(pk(K),v:pkh(K))", "or_d(pk(K),d:v:older(1))",
        "l:pk(K)", "u:pk(K)", "t:v:pk(K)", "and_b(pk(K),a:pk(K))", "or_b(pk(K),s:pk(K))", "or_i(pk(K),pk(K))",
        "thresh(2,pk(K),s:pk(K),sln:older(1))", "multi(1,K,K)", "c:pk_k(K)", "c:pk_h(K)", "n:after(1)",
        "and_v(v:sha256(H),and_v(v:hash256(H),and_v(v:ripemd160(h),hash160(h))))",
    ])
    func markersNeverOverclaim(_ template: String) throws {
        let key = "02" + String(repeating: "11", count: 32)
        let source = template.replacing("K", with: key).replacing("H", with: String(repeating: "ab", count: 32))
            .replacing("(h)", with: "(" + String(repeating: "cd", count: 20) + ")")
        let generator = Generator(context: .p2wsh, interpolations: [])
        let ast = try #require(try ASTNode(source))
        let generated = try generator.generate(ast)
        #expect(generated.markers.isSubset(of: generated.properties.mods), "\(source)")
        #expect(generated.properties.type == .B)
    }

    @Test func multiAInTapscript() {
        let key = String(repeating: "11", count: 32)
        let bytes = Array(repeating: "0x11", count: 32).joined(separator: ", ")
        let keyCode = "BitcoinMiniscriptBuilder.MiniscriptMacroSupport.key([\(bytes)], .tapscript)"
        expand(
            #"#miniscript("multi_a(1,\#(key),\(k))", context: .tapscript)"#,
            "BitcoinMiniscriptBuilder.Tapscript.miniscript(BitcoinMiniscriptBuilder.MultiA(1, \(keyCode), (k)))")
    }

    @Test func malleableWarning() {
        let one = "BitcoinMiniscriptBuilder.One<BitcoinMiniscriptBuilder.P2WSH>()"
        warns(
            #"#miniscript("or_i(1,1)", checkSanity: true)"#,
            "BitcoinMiniscriptBuilder.P2WSH.miniscript(BitcoinMiniscriptBuilder.OrI(\(one), \(one)))",
            [
                "Not sane: a third party could change some satisfactions (the expression is malleable)",
                "Not sane: it can be satisfied without a signature",
            ])
        fails(
            #"#miniscript("pk(\(k))", checkSanity: maybe)"#, "#miniscript checkSanity must be written as true or false")
    }

    @Test func refusesWhatSwiftCantCompile() {
        let message =
            "Too deeply nested for Swift code, which allows 256 levels: parse it at run time with Miniscript(_:context:)"
        fails("#miniscript(\"" + String(repeating: "n:", count: 300) + "pk(\\(k))\")", message)
        // Each subexpression after the 20th nests the generated list one level deeper.
        fails("#miniscript(\"thresh(1,pk(\\(k))" + String(repeating: ",s:pk(\\(k))", count: 300) + ")\")", message)
    }

    @Test func reportsInvalidMiniscript() {
        fails(
            #"#miniscript("s:pk_h(\(k))")"#,
            "Invalid Miniscript: a wrapper's argument doesn't have the required type or properties")
        fails(
            #"#miniscript("multi(1,\(k))", context: .tapscript)"#,
            "Invalid Miniscript: 'multi' isn't available in this script context")
        fails(#"#miniscript("v:pk(\(k))")"#, "Invalid Miniscript: the top-level expression must be of type B")
        fails(#"#miniscript("older(0)")"#, "Invalid Miniscript: an argument value is out of range")
        fails(#"#miniscript("and_v(pk(\(k)))")"#, "Invalid Miniscript: wrong number of arguments for 'and_v'")
        fails(#"#miniscript("thresh(\(k),pk(\(a)))")"#, "Invalid Miniscript: k in thresh must be a literal number")
        fails(
            #"#miniscript("pk(abcd)")"#, "Expected a 33-byte compressed public key in hex, or an interpolated PublicKey"
        )
        fails(#"#miniscript(source)"#, "#miniscript expects a string literal")
        fails(#"#miniscript("sha256(abcd)")"#, "Expected a 32-byte hash in hex, or an interpolated [UInt8]")
        fails(#"#miniscript("pk(\(a: k))")"#, "#miniscript interpolations take a single unlabeled value")
    }
}
