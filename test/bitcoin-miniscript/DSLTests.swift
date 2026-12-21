import BitcoinBase
import BitcoinCrypto
import Testing

@testable import BitcoinMiniscript

struct DSLTests {
    static let key = SecretKey().pubkey
    static let hash20 = [UInt8](repeating: 0xab, count: 20)
    static let hash32 = [UInt8](repeating: 0xcd, count: 32)

    /// DSL expressions of every basic type, covering every fragment and wrapper.
    static let corpus: [any MiniscriptExp] = {
        let key = Self.key
        return [
            Zero(), One(), PK_K(key), PK_H(key), PK(key), PKH(key), Older(1), Older(0x40_0001), After(500_000_000),
            SHA256(hash32), Hash256(hash32), RIPEMD160(hash20), Hash160(hash20),
            A ¦ PK(key), S ¦ PK(key), C ¦ PK_H(key), T ¦ V ¦ PK(key), D ¦ V ¦ Older(1), V ¦ PK(key),
            J ¦ PK(key), N ¦ Older(1), L ¦ PK(key), U ¦ Older(1), SLN ¦ Older(144), AJC ¦ PK_K(key),
            AndOr(PK(key), Older(1), PK(key)), AndOr(PK(key), PK_K(key), PK_H(key)),
            AndOr(PK(key), V ¦ PK(key), V ¦ Older(1)), AndOr(Zero(), One(), Zero()),
            AndV(V ¦ PK(key), PK(key)), AndV(V ¦ One(), PK_K(key)), AndV(V ¦ Older(1), V ¦ After(1)),
            AndB(PK(key), S ¦ PK(key)), AndB(One(), A ¦ PK(key)),
            AndN(PK(key), Older(1)), AndN(Zero(), One()),
            OrB(PK(key), S ¦ PK(key)), OrB(Zero(), A ¦ Zero()),
            OrC(PK(key), V ¦ PK(key)), OrD(PK(key), PKH(key)), OrD(Zero(), One()),
            OrI(PK(key), Older(1)), OrI(PK_K(key), PK_H(key)), OrI(V ¦ PK(key), V ¦ Older(1)), OrI(Zero(), Zero()),
            Thresh(1, PK(key)), Thresh(1, Zero()),
            Thresh(2, PK(key), S ¦ PK(key), SLN ¦ Older(1)),
            Thresh(3, PK(key), S ¦ PK(key), A ¦ PK(key), S ¦ PK(key), SLN ¦ After(1)),
            Multi(1, key), Multi(2, key, key, key), MultiA(1, key, key),
            try! VerifiedO(AndV(V ¦ PK(key), Zero())), try! VerifiedN(AndV(V ¦ One(), PK(key))),
            try! VerifiedD(OrI(Older(1), Zero())),
        ]
    }()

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
        #expect(try ast.properties == exp.properties, "\(exp)")
        #expect(try ast.evaluated == exp.compiled, "\(exp)")
        #expect(Self.basicType(exp) == exp.properties.type, "\(exp)")
    }

    @Test(arguments: corpus.indices) func markersAreSound(_ i: Int) {
        let exp = Self.corpus[i]
        #expect(Self.markers(exp).isSubset(of: exp.properties.mods), "\(exp)")
    }

    @Test func verifiedUnlocksDisjunctiveProperties() throws {
        let key = Self.key
        // and_v(v:pk,0) is `o` through oX·zY, so `s:` accepts it.
        let o = S ¦ (try VerifiedO(AndV(V ¦ PK(key), Zero())))
        #expect(try Miniscript("and_b(pk(\(key.compressedData!.hex)),\(o))").properties.type == .B)
        // and_v(v:1,pk) is `n` through zX·nY, so `j:` accepts it.
        let n = J ¦ (try VerifiedN(AndV(V ¦ One(), PK(key))))
        #expect(try Miniscript(n.description).properties == n.properties)
        // or_i(older(1),0) is `d` through dZ, so `or_b` accepts it.
        let d = OrB(try VerifiedD(OrI(Older(1), Zero())), S ¦ PK(key))
        #expect(try Miniscript(d.description).properties == d.properties)
        // thresh with a single `o` subexpression is `o`.
        let t = S ¦ (try VerifiedO(Thresh(1, PK(key))))
        #expect(t.properties.type == .W)
        // Verified adds nothing to the Miniscript or the script.
        #expect(o.description == "s:and_v(v:pk(\(key.compressedData!.hex)),0)")
        #expect(o.compiled == [.swap] + (V ¦ PK(key)).compiled + [.zero])
    }

    @Test func verifiedRejectsMissingProperties() {
        let key = Self.key
        #expect(throws: ParseError.missingProperty(.o)) { try VerifiedO(AndV(V ¦ PK(key), PK(key))) }
        #expect(throws: ParseError.missingProperty(.n)) { try VerifiedN(Older(1)) }
        #expect(throws: ParseError.missingProperty(.d)) { try VerifiedD(OrI(Older(1), Older(2))) }
    }

    @Test func andNIsDissatisfiable() {
        let key = Self.key
        // and_n(X,Y) = andor(X,Y,0) is always `d`, so it can be the X of or_b.
        let exp = OrB(AndN(PK(key), PK(key)), S ¦ PK(key))
        #expect(exp.properties.mods.contains(.d))
        #expect(Self.markers(AndN(PK(key), PK(key))) == [.d, .u])
    }

    @Test func threshTakesAnyNumberOfSubexpressions() throws {
        let key = Self.key
        let exp = Thresh(4, PK(key), S ¦ PK(key), S ¦ PK(key), S ¦ PK(key), S ¦ PK(key), SLN ¦ Older(1))
        let hex = key.compressedData!.hex
        #expect(exp.description == "thresh(4,pk(\(hex)),s:pk(\(hex)),s:pk(\(hex)),s:pk(\(hex)),s:pk(\(hex)),sln:older(1))")
        #expect(exp.compiled.suffix(3) == [.add, .constant(4), .equal])
        #expect(exp.compiled.count { $0 == .add } == 5)
        #expect(try Miniscript(exp.description).evaluated == exp.compiled)
    }

    @Test func timelockMixing() {
        #expect(!AndV(V ¦ Older(1), Older(0x40_0001)).properties.k)
        #expect(OrI(Older(1), Older(0x40_0001)).properties.k)
        #expect(!Thresh(2, PK(Self.key), SLN ¦ After(1), SLN ¦ After(500_000_000)).properties.k)
        #expect(Thresh(1, PK(Self.key), SLN ¦ After(1), SLN ¦ After(500_000_000)).properties.k)
    }
}
