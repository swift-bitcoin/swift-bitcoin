import BitcoinBase
import BitcoinCrypto
import Testing

@testable import BitcoinMiniscript
@testable import BitcoinMiniscriptBuilder

/// The DSL and the parser give the same script, properties, resources and sanity for the same expression.
struct ParserAgreementTests {
    static let keys = (0..<3).map { _ in SecretKey().publicKey }

    @Test func corpusRoundTrips() throws {
        for exp in DSLTests.corpus {
            guard let exp = exp as? any ExpB else { continue }
            let miniscript = try Miniscript(exp.description, context: exp.context)
            #expect(miniscript.compiled == exp.compiled, "\(exp)")
            let decoded = try Miniscript(
                decoding: Script(miniscript.compiled), context: miniscript.context, keys: [DSLTests.key])
            #expect(decoded.compiled == miniscript.compiled, "\(exp)")
        }
    }

    @Test func timelockMixing() throws {
        // Different `or` branches may use different timelock kinds; `and` branches may not.
        for (exp, k) in [
            (P2WSH.miniscript(OrI(Older(1), Older(0x0040_ffff))) as any ExpB, true),
            (P2WSH.miniscript(AndV(V ∶ Older(1), Older(0x0040_ffff))), false),
            (P2WSH.miniscript(OrI(After(1), Older(0x0040_ffff))), true),
        ] {
            let miniscript = try Miniscript(exp.description)
            #expect(miniscript.compiled == exp.compiled)
            #expect(miniscript.properties.k == k)
            #expect(exp.properties.k == k)
        }
    }

    @Test func tWrapperIsNotDissatisfiable() {
        let t: Any = P2WSH.miniscript(T ∶ V ∶ PK(Self.keys[0]))
        #expect(!(t is any ModD))
        #expect(t is any ModO & ModN & ModU)
    }

    @Test func dWrapperIsNotUnitInP2WSH() {
        let d: Any = P2WSH.miniscript(D ∶ V ∶ Older(1))
        #expect(!(d is any ModU))
        #expect(d is any ModO & ModN & ModD)
    }

    @Test func resources() throws {
        let exp = P2WSH.miniscript(OrD(PK(Self.keys[1]), AndV(V ∶ PKH(Self.keys[2]), Older(144))))
        #expect(exp.resources == (try Miniscript(exp.description)).resources)
        #expect(exp.resources.satisfaction?.size == 1 + 73 + 34)
    }

    @Test func sanity() throws {
        let key1 = Self.keys[1]
        let key2 = Self.keys[2]
        let sane = P2WSH.miniscript(OrD(PK(key1), AndV(V ∶ PK(key2), Older(144))))
        #expect(sane.isSane)
        #expect(try Miniscript(sane.description).isSane)

        let duplicate = P2WSH.miniscript(AndV(V ∶ PK(key1), PK(key1)))
        #expect(duplicate.sanityIssues == [.duplicateKey])

        let malleable = P2WSH.miniscript(OrI(PK(key1), Older(144)))
        // Non-malleable: the timelock branch can't be stripped of anything, but it needs no signature.
        #expect(malleable.sanityIssues == [.noSignatureRequired])
        #expect(try Miniscript(malleable.description).sanityIssues == malleable.sanityIssues)
    }

    @Test func satisfaction() throws {
        let a = Self.keys[1]
        let b = Self.keys[2]
        let exp = P2WSH.miniscript(OrD(PK(a), AndV(V ∶ PK(b), Older(144))))
        let satisfier = Satisfier(signatures: [b: [1, 2, 3]], sequence: .init(locktimeBlocks: 144))
        #expect(try exp.satisfaction(using: satisfier) == Miniscript(exp.description).satisfaction(using: satisfier))
    }

    @Test func multi() throws {
        let k = (0..<20).map { _ in SecretKey().publicKey }
        let multiA = MultiA(2, k[0], k[1], k[2])
        #expect(try Miniscript(multiA.description, context: .tapscript).compiled == multiA.compiled)
        let multi = Multi(
            17, k[0], k[1], k[2], k[3], k[4], k[5], k[6], k[7], k[8], k[9], k[10], k[11], k[12], k[13], k[14], k[15],
            k[16], k[17], k[18], k[19])
        #expect(try Miniscript(multi.description).compiled == multi.compiled)
    }
}
