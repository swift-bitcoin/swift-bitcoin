import BitcoinBase
import BitcoinCrypto
import Testing

@testable import BitcoinMiniscript
@testable import BitcoinMiniscriptBuilder

struct DSLTests {
    static let key = SecretKey().publicKey
    static let hash20 = [UInt8](repeating: 0xab, count: 20)
    static let hash32 = [UInt8](repeating: 0xcd, count: 32)

    /// DSL expressions of every basic type in context `Ctx`, covering every fragment and wrapper.
    static func corpus<Ctx: ScriptContext>(_: Ctx.Type) -> [any MiniscriptExp] {
        let key = Self.key
        func e<E: MiniscriptExp>(_ exp: E) -> any MiniscriptExp where E.Context == Ctx { exp }
        let contextual: [any MiniscriptExp] =
            Ctx.context == .p2wsh
            ? [Multi(1, key), Multi(2, key, key, key)] : [MultiA(1, key), MultiA(2, key, key, key)]
        var all = contextual
        all += [
            e(Zero()), e(One()), e(PK_K(key)), e(PK_H(key)), e(PK(key)), e(PKH(key)), e(Older(1)), e(Older(0x40_0001)),
        ]
        all += [e(After(500_000_000)), e(SHA256(hash32)), e(Hash256(hash32)), e(RIPEMD160(hash20)), e(Hash160(hash20))]
        all += [
            e(A ∶ PK(key)), e(S ∶ PK(key)), e(C ∶ PK_H(key)), e(T ∶ V ∶ PK(key)), e(D ∶ V ∶ Older(1)), e(V ∶ PK(key)),
        ]
        all += [
            e(J ∶ PK(key)), e(N ∶ Older(1)), e(L ∶ PK(key)), e(U ∶ Older(1)), e(SLN ∶ Older(144)), e(AJC ∶ PK_K(key)),
        ]
        all += [e(AndOr(PK(key), Older(1), PK(key))), e(AndOr(PK(key), PK_K(key), PK_H(key)))]
        all += [e(AndOr(PK(key), V ∶ PK(key), V ∶ Older(1))), e(AndOr(Zero(), One(), Zero()))]
        all += [e(AndV(V ∶ PK(key), PK(key))), e(AndV(V ∶ One(), PK_K(key))), e(AndV(V ∶ Older(1), V ∶ After(1)))]
        all += [e(AndB(PK(key), S ∶ PK(key))), e(AndB(One(), A ∶ PK(key)))]
        all += [e(AndN(PK(key), Older(1))), e(AndN(Zero(), One()))]
        all += [e(OrB(PK(key), S ∶ PK(key))), e(OrB(Zero(), A ∶ Zero()))]
        all += [e(OrC(PK(key), V ∶ PK(key))), e(OrD(PK(key), PKH(key))), e(OrD(Zero(), One()))]
        all += [e(OrI(PK(key), Older(1))), e(OrI(PK_K(key), PK_H(key))), e(OrI(V ∶ PK(key), V ∶ Older(1)))]
        all += [e(OrI(Zero(), Zero()))]
        all += [e(Thresh(1, PK(key))), e(Thresh(1, Zero()))]
        all += [e(Thresh(2, PK(key), S ∶ PK(key), SLN ∶ Older(1)))]
        all += [e(Thresh(3, PK(key), S ∶ PK(key), A ∶ PK(key), S ∶ PK(key), SLN ∶ After(1)))]
        all += [e(try! VerifiedO(AndV(V ∶ PK(key), Zero()))), e(try! VerifiedN(AndV(V ∶ One(), PK(key))))]
        all += [e(try! VerifiedD(OrI(Older(1), Zero())))]
        return all
    }

    static let corpus = corpus(P2WSH.self) + corpus(Tapscript.self)

    /// The properties the DSL declares at compile time through marker conformances.
    static func markers(_ exp: Any) -> Set<TypeModifier> {
        var mods = Set<TypeModifier>()
        if exp is any ModZ { mods.insert(.z) }
        if exp is any ModO { mods.insert(.o) }
        if exp is any ModN { mods.insert(.n) }
        if exp is any ModD { mods.insert(.d) }
        if exp is any ModU { mods.insert(.u) }
        return mods
    }

    static func basicType(_ exp: Any) -> ExpressionType? {
        switch exp {
        case is any ExpB: .B
        case is any ExpK: .K
        case is any ExpV: .V
        case is any ExpW: .W
        default: nil
        }
    }

    @Test(arguments: corpus.indices) func matchesParser(_ i: Int) throws {
        let exp = Self.corpus[i]
        let ast = try #require(try ASTNode(exp.description)).desugared
        #expect(try ast.properties(in: exp.context) == exp.properties, "\(exp)")
        #expect(try ast.compiled(in: exp.context) == exp.compiled, "\(exp)")
        #expect(Self.basicType(exp) == exp.properties.type, "\(exp)")
    }

    @Test(arguments: corpus.indices) func markersAreSound(_ i: Int) {
        let exp = Self.corpus[i]
        #expect(Self.markers(exp).isSubset(of: exp.properties.mods), "\(exp)")
    }

    @Test func scriptFromExpression() {
        let exp = P2WSH.miniscript(PK(Self.key))
        #expect(Script(exp) == Script(exp.compiled))
    }

    @Test func verifiedUnlocksDisjunctiveProperties() throws {
        let key = Self.key
        // and_v(v:pk,0) is `o` through oX·zY, so `s:` accepts it.
        let o = P2WSH.miniscript(S ∶ (try VerifiedO(AndV(V ∶ PK(key), Zero()))))
        #expect(try Miniscript("and_b(pk(\(key.compressedData!.hex)),\(o))").properties.type == .B)
        // and_v(v:1,pk) is `n` through zX·nY, so `j:` accepts it.
        let n = P2WSH.miniscript(J ∶ (try VerifiedN(AndV(V ∶ One(), PK(key)))))
        #expect(try Miniscript(n.description).properties == n.properties)
        // or_i(older(1),0) is `d` through dZ, so `or_b` accepts it.
        let d = P2WSH.miniscript(OrB(try VerifiedD(OrI(Older(1), Zero())), S ∶ PK(key)))
        #expect(try Miniscript(d.description).properties == d.properties)
        // thresh with a single `o` subexpression is `o`.
        let t = P2WSH.miniscript(S ∶ (try VerifiedO(Thresh(1, PK(key)))))
        #expect(t.properties.type == .W)
        // Verified adds nothing to the Miniscript or the script.
        #expect(o.description == "s:and_v(v:pk(\(key.compressedData!.hex)),0)")
        #expect(o.compiled == [.swap] + P2WSH.miniscript(V ∶ PK(key)).compiled + [.zero])
    }

    @Test func verifiedRejectsMissingProperties() {
        let key = Self.key
        #expect(throws: ParseError.missingProperty(.o)) { try VerifiedO(P2WSH.miniscript(AndV(V ∶ PK(key), PK(key)))) }
        #expect(throws: ParseError.missingProperty(.n)) { try VerifiedN(P2WSH.Older(1)) }
        #expect(throws: ParseError.missingProperty(.d)) { try VerifiedD(P2WSH.miniscript(OrI(Older(1), Older(2)))) }
    }

    @Test func andNIsDissatisfiable() {
        let key = Self.key
        // and_n(X,Y) = andor(X,Y,0) is always `d`, so it can be the X of or_b.
        let exp = P2WSH.miniscript(OrB(AndN(PK(key), PK(key)), S ∶ PK(key)))
        #expect(exp.properties.mods.contains(.d))
        #expect(Self.markers(P2WSH.miniscript(AndN(PK(key), PK(key)))) == [.d, .u])
    }

    @Test func threshTakesAnyNumberOfSubexpressions() throws {
        let key = Self.key
        let exp = P2WSH.miniscript(
            Thresh(4, PK(key), S ∶ PK(key), S ∶ PK(key), S ∶ PK(key), S ∶ PK(key), SLN ∶ Older(1)))
        let hex = key.compressedData!.hex
        #expect(
            exp.description == "thresh(4,pk(\(hex)),s:pk(\(hex)),s:pk(\(hex)),s:pk(\(hex)),s:pk(\(hex)),sln:older(1))")
        #expect(exp.compiled.suffix(3) == [.add, .constant(4), .equal])
        #expect(exp.compiled.count { $0 == .add } == 5)
        #expect(try Miniscript(exp.description).compiled == exp.compiled)
    }

    @Test func threshBuilderMatchesTheCommaForm() throws {
        let key = Self.key
        let comma = P2WSH.miniscript(Thresh(2, PK(key), S ∶ PK(key), SLN ∶ Older(144)))
        let block = Thresh(2) {
            P2WSH.PK(key)
            S ∶ PK(key)
            SLN ∶ Older(144)
        }
        // Both forms build the same type.
        #expect(type(of: comma) == type(of: block))
        #expect(block.description == comma.description)
        #expect(block.compiled == comma.compiled)
    }

    @Test func threshBuilderLoops() throws {
        let keys = (0..<25).map { _ in SecretKey().publicKey }
        let exp = Tapscript.miniscript(
            Thresh(13) {
                PK(keys[0])
                for key in keys.dropFirst() { S ∶ PK(key) }
                SLN ∶ After(1)
            })
        #expect(exp.subexpressions.count == 26)
        #expect(exp.compiled.count { $0 == .add } == 25)
        #expect(try Miniscript(exp.description, context: .tapscript).compiled == exp.compiled)
        #expect(exp.properties == (try Miniscript(exp.description, context: .tapscript)).properties)
    }

    @Test func threshIsZWhenEverySubexpressionIs() {
        // No `W` expression is `z`, so only a single-subexpression thresh can be.
        let z = Thresh(1) { P2WSH.Zero() }
        #expect(Self.markers(P2WSH.miniscript(z)).contains(.z))
        #expect(
            !Self.markers(
                P2WSH.miniscript(
                    Thresh(1) {
                        Zero()
                        S ∶ PK(Self.key)
                    })
            ).contains(.z))
    }

    @Test func timelockMixing() {
        #expect(!P2WSH.miniscript(AndV(V ∶ Older(1), Older(0x40_0001))).properties.k)
        #expect(P2WSH.miniscript(OrI(Older(1), Older(0x40_0001))).properties.k)
        #expect(!P2WSH.miniscript(Thresh(2, PK(Self.key), SLN ∶ After(1), SLN ∶ After(500_000_000))).properties.k)
        #expect(P2WSH.miniscript(Thresh(1, PK(Self.key), SLN ∶ After(1), SLN ∶ After(500_000_000))).properties.k)
    }
}
