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
            "BitcoinMiniscript.P2WSH.miniscript(BitcoinMiniscript.AndV(BitcoinMiniscript.V_(BitcoinMiniscript.PK<BitcoinMiniscript.P2WSH>((key))), BitcoinMiniscript.Older<BitcoinMiniscript.P2WSH>(144)))"
        )
        expand(
            #"#miniscript("pk(\(key))", context: .tapscript)"#,
            "BitcoinMiniscript.Tapscript.miniscript(BitcoinMiniscript.PK<BitcoinMiniscript.Tapscript>((key)))")
    }

    @Test func insertsVerifiedWhereMarkersCantProveAProperty() {
        // and_v(v:pk,0) is `o` by oX·zY, which the DSL's AndV doesn't declare; s: needs `o`.
        expand(
            #"#miniscript("and_b(pk(\(k)),s:and_v(v:pk(\(k)),0))")"#,
            "BitcoinMiniscript.P2WSH.miniscript(BitcoinMiniscript.AndB(BitcoinMiniscript.PK<BitcoinMiniscript.P2WSH>((k)), BitcoinMiniscript.S_((try! BitcoinMiniscript.VerifiedO(BitcoinMiniscript.AndV(BitcoinMiniscript.V_(BitcoinMiniscript.PK<BitcoinMiniscript.P2WSH>((k))), BitcoinMiniscript.Zero<BitcoinMiniscript.P2WSH>()))))))"
        )
        // or_i(older(1),0) is `d` by dZ; or_b needs `d`.
        expand(
            #"#miniscript("or_b(or_i(older(1),0),s:pk(\(k)))")"#,
            "BitcoinMiniscript.P2WSH.miniscript(BitcoinMiniscript.OrB((try! BitcoinMiniscript.VerifiedD(BitcoinMiniscript.OrI(BitcoinMiniscript.Older<BitcoinMiniscript.P2WSH>(1), BitcoinMiniscript.Zero<BitcoinMiniscript.P2WSH>()))), BitcoinMiniscript.S_(BitcoinMiniscript.PK<BitcoinMiniscript.P2WSH>((k)))))"
        )
    }

    @Test func literalHashesAndKeys() {
        let hash = String(repeating: "ab", count: 20)
        let bytes = Array(repeating: "0xab", count: 20).joined(separator: ", ")
        expand(
            #"#miniscript("hash160(\#(hash))")"#,
            "BitcoinMiniscript.P2WSH.miniscript(BitcoinMiniscript.Hash160<BitcoinMiniscript.P2WSH>([\(bytes)]))")
        let key = "02" + String(repeating: "11", count: 32)
        let keyBytes = (["0x02"] + Array(repeating: "0x11", count: 32)).joined(separator: ", ")
        expand(
            #"#miniscript("pk(\#(key))")"#,
            "BitcoinMiniscript.P2WSH.miniscript(BitcoinMiniscript.PK<BitcoinMiniscript.P2WSH>(BitcoinMiniscript.MiniscriptMacroSupport.key([\(keyBytes)], .p2wsh)))"
        )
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
        fails(#"#miniscript("pk(abcd)")"#, "Expected a 33-byte compressed public key in hex, or an interpolated PublicKey")
        fails(#"#miniscript(source)"#, "#miniscript expects a string literal")
    }
}
