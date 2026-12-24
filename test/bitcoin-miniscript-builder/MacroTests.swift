import BitcoinBase
import BitcoinCrypto
import BitcoinMiniscript
import BitcoinMiniscriptBuilder
import Testing

struct MacroTests {
    let key1 = SecretKey().publicKey
    let key2 = SecretKey().publicKey

    @Test func expandsToTheDSL() throws {
        let exp = #miniscript("and_v(v:pk(\(key1)),or_d(pk(\(key2)),older(12960)))")
        // The value is the DSL expression you would write by hand.
        let dsl = P2WSH.miniscript(AndV(V ∶ PK(key1), OrD(PK(key2), Older(12960))))
        #expect(exp is AndV<V_<PK<P2WSH>>, OrD<PK<P2WSH>, Older<P2WSH>>>)
        #expect(exp.description == dsl.description)
        #expect(exp.compiled == dsl.compiled)
        #expect(exp.properties == dsl.properties)
        #expect(try Miniscript(exp.description).compiled == exp.compiled)
        // A sane expression expands without warnings.
        #expect(#miniscript("and_v(v:pk(\(key1)),or_d(pk(\(key2)),older(12960)))", checkSanity: true).isSane)
    }

    /// The macro's value must agree with the parser on the same source.
    func agreesWithParser(_ exp: any ExpB, context: Miniscript.Context = .p2wsh) throws {
        let parsed = try Miniscript(exp.description, context: context)
        #expect(parsed.compiled == exp.compiled)
        #expect(parsed.properties == exp.properties)
        #expect(exp.context == context)
    }

    @Test func tapscriptUsesXOnlyKeysAndMultiA() throws {
        let exp = #miniscript("and_v(v:multi_a(1,\(key1),\(key2)),pk(\(key1)))", context: .tapscript)
        #expect(exp is AndV<V_<MultiA>, PK<Tapscript>>)
        #expect(exp.compiled == Tapscript.miniscript(AndV(V ∶ MultiA(1, key1, key2), PK(key1))).compiled)
        // x-only keys are 32 bytes.
        #expect(exp.compiled.contains(.pushBytes(Array(key1.xOnlyData))))
        try agreesWithParser(exp, context: .tapscript)
    }

    @Test func insertsVerifiedForDisjunctiveProperties() throws {
        // `o` of and_v(v:pk,0) comes from oX·zY; `n` of and_v(v:1,pk) from nX+zX·nY; `d` of or_i(older,0) from dZ.
        let o = #miniscript("and_b(pk(\(key1)),s:and_v(v:pk(\(key2)),0))")
        let n = #miniscript("j:and_v(v:1,pk(\(key1)))")
        let d = #miniscript("or_b(or_i(older(1),0),s:pk(\(key1)))")
        #expect(o is AndB<PK<P2WSH>, S_<VerifiedO<AndV<V_<PK<P2WSH>>, Zero<P2WSH>>>>>)
        #expect(n is J_<VerifiedN<AndV<V_<One<P2WSH>>, PK<P2WSH>>>>)
        #expect(d is OrB<VerifiedD<OrI<Older<P2WSH>, Zero<P2WSH>>>, S_<PK<P2WSH>>>)
        for exp in [o, n, d] { try agreesWithParser(exp) }
    }

    @Test func hexLiteralsAndInterpolatedValues() throws {
        let image = [UInt8](repeating: 0xab, count: 32)
        let blocks = 4032
        let hex = #miniscript(
            "and_v(v:sha256(abababababababababababababababababababababababababababababababab),older(\(blocks)))")
        let interpolated = #miniscript("and_v(v:sha256(\(image)),older(\(blocks)))")
        #expect(hex.compiled == interpolated.compiled)
        try agreesWithParser(hex)

        let keyHex = #miniscript("pk(0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798)")
        #expect(
            keyHex.compiled
                == P2WSH.miniscript(
                    PK(PublicKey([UInt8](hex: "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798")!)!)
                ).compiled)
    }

    @Test func threshAboveTheGeneratedAritiesUsesThePack() throws {
        let keys = (0..<21).map { _ in SecretKey().publicKey }
        let exp = #miniscript(
            """
            thresh(11,pk(\(keys[0])),s:pk(\(keys[1])),s:pk(\(keys[2])),s:pk(\(keys[3])),s:pk(\(keys[4])),\
            s:pk(\(keys[5])),s:pk(\(keys[6])),s:pk(\(keys[7])),s:pk(\(keys[8])),s:pk(\(keys[9])),s:pk(\(keys[10])),\
            s:pk(\(keys[11])),s:pk(\(keys[12])),s:pk(\(keys[13])),s:pk(\(keys[14])),s:pk(\(keys[15])),\
            s:pk(\(keys[16])),s:pk(\(keys[17])),s:pk(\(keys[18])),s:pk(\(keys[19])),s:pk(\(keys[20])))
            """)
        try agreesWithParser(exp)
    }
}
