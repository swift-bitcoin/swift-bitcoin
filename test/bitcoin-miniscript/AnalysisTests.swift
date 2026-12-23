import BitcoinCrypto
import BitcoinMiniscript
import BitcoinMiniscriptCore
import Testing

struct AnalysisTests {
    static func miniscript(_ template: String, _ context: Miniscript.Context = .p2wsh) throws -> Miniscript {
        try Miniscript(SanityTests.source(template, context), context: context)
    }

    /// Byte sizes as Bitcoin Core's `CalcWitnessSize` gives them: signatures of 73 bytes (P2WSH) or 66 (Tapscript),
    /// keys of 34 or 33, preimages of 33, `1` of 2 and the empty element of 1, length prefixes included.
    @Test(arguments: [
        ("pk(K1)", Miniscript.Context.p2wsh, 73, 1),
        ("pk(K1)", .tapscript, 66, 1),
        ("pkh(K1)", .p2wsh, 73 + 34, 1 + 34),
        ("pkh(K1)", .tapscript, 66 + 33, 1 + 33),
        ("multi(2,K1,K2,K3)", .p2wsh, 1 + 2 * 73, 3),
        ("multi_a(2,K1,K2,K3)", .tapscript, 2 * 66 + 1, 3),
        // 1 selects the first branch, an empty element the second.
        ("or_i(pk(K1),pk(K2))", .p2wsh, 2 + 73, 2 + 1),
        // and_v has no dissatisfaction, so neither has or_d.
        ("or_d(pk(K1),and_v(v:pkh(K2),older(144)))", .p2wsh, 1 + 73 + 34, nil),
        ("and_v(v:pk(K1),sha256(H))", .p2wsh, 73 + 33, nil),
        // d: pushes 1 to run X, an empty element to skip it; j: dissatisfied with an empty element.
        ("or_b(pk(K1),sdv:older(144))", .p2wsh, 73 + 1, 1 + 1),
        ("andor(pk(K1),pk(K2),j:and_v(v:pk(K3),older(144)))", .p2wsh, 73 + 73, 1 + 1),
        ("thresh(2,pk(K1),s:pk(K2),s:pk(K3))", .p2wsh, 1 + 2 * 73, 3),
    ] as [(String, Miniscript.Context, Int, Int?)])
    func witnessSizes(_ template: String, _ context: Miniscript.Context, satisfaction: Int, dissatisfaction: Int?) throws {
        let resources = try Self.miniscript(template, context).resources
        #expect(resources.satisfaction?.size == satisfaction)
        #expect(resources.dissatisfaction?.size == dissatisfaction)
    }

    /// Provides everything at its largest: maximum-size signatures, any preimage, every timelock.
    struct Everything: MiniscriptSatisfier {
        func signature(for key: PublicKey, in context: Miniscript.Context) -> Availability<[UInt8]> {
            .available([UInt8](repeating: 1, count: context == .tapscript ? 65 : 72))
        }
        func preimage(for hash: [UInt8], _ function: Miniscript.HashFunction) -> Availability<[UInt8]> {
            .available([UInt8](repeating: 2, count: 32))
        }
        func checkOlder(_ n: Int) -> Bool { true }
        func checkAfter(_ n: Int) -> Bool { true }
    }

    /// No satisfaction is larger than the worst case, nor has more elements.
    @Test(arguments: [Miniscript.Context.p2wsh, .tapscript])
    func satisfactionsFitTheWorstCase(_ context: Miniscript.Context) throws {
        var checked = 0
        for vector in SanityTests.validity + SanityTests.generated where vector.mode.contains(.valid) {
            guard let miniscript = try? Self.miniscript(vector.miniscript, context),
                let satisfaction = try? miniscript.satisfaction(using: Everything(), allowMalleable: true)
            else { continue }
            let worst = try #require(miniscript.resources.satisfaction)
            #expect(satisfaction.size <= worst.size, "\(vector.miniscript)")
            #expect(satisfaction.witness.count <= worst.elements, "\(vector.miniscript)")
            checked += 1
        }
        #expect(checked >= 40)
    }

    @Test func dslAndParserAgree() throws {
        let exp = P2WSH.miniscript(OrD(PK(SanityTests.keys[1]), AndV(V∶PKH(SanityTests.keys[2]), Older(144))))
        #expect(exp.resources == (try Miniscript(exp.description)).resources)
        #expect(exp.resources.satisfaction?.size == 1 + 73 + 34)
    }

    @Test func impossibleDissatisfaction() throws {
        let analysis = try Self.miniscript("and_v(v:pk(K1),pk(K2))").analysis
        #expect(analysis.resources.dissatisfaction == nil)
        #expect("\(analysis)".contains("Dissatisfaction: impossible"))
        #expect("\(analysis)".contains("Sane"))
    }

    @Test func subexpressions() throws {
        let analysis = try Self.miniscript("and_v(v:pk(K1),thresh(1,pk(K2),s:pk(K3)))").analysis
        let key1 = SanityTests.source("K1", .p2wsh), key2 = SanityTests.source("K2", .p2wsh)
        let key3 = SanityTests.source("K3", .p2wsh)
        #expect(analysis.subexpressions.map(\.depth) == [0, 1, 2, 3, 1, 2, 3, 2, 3, 4])
        // Numbers and keys are part of their fragment; `1` and `0` only count as subexpressions where an expression
        // goes.
        #expect(analysis.subexpressions.map(\.expression) == [
            "and_v", "v:", "c:", "pk_k(\(key1))", "thresh(1)", "c:", "pk_k(\(key2))", "s:", "c:", "pk_k(\(key3))",
        ])
        #expect(analysis.subexpressions[1].properties.type == .V)
        #expect(analysis.subexpressions[7].properties.type == .W)
        #expect(try Self.miniscript("and_v(v:pk(K1),1)").analysis.subexpressions.last?.expression == "1")
        #expect(try Self.miniscript("and_v(v:pk(K1),older(1))").analysis.subexpressions.last?.expression == "older(1)")
    }

    /// The dissatisfaction goes through the only branch that has one, as in Bitcoin Core.
    @Test func report() throws {
        let analysis = try Self.miniscript("or_i(pk(K1),older(144))").analysis
        let key = SanityTests.source("K1", .p2wsh)
        #expect("\(analysis)" == """
            Script: 42 bytes
            Satisfaction: 2 elements, 75 bytes; stack 2; 5 operations
            Dissatisfaction: 2 elements, 3 bytes; stack 2; 5 operations
            Not sane: noSignatureRequired
            [Bdemk] or_i
              [Bondusemk] c:
                [Kondusemk] pk_k(\(key))
              [Bzfmk] older(144)
            """)
    }
}
