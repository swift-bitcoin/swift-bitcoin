import BitcoinBase
import BitcoinCrypto
import BitcoinMiniscriptCore
import Crypto
import Testing

@testable import BitcoinMiniscript

struct PolicyTests {
    static let keys = SanityTests.keys
    /// `K0`…`K20`, compressed (P2WSH) or x-only (Tapscript).
    static func source(_ template: String, _ context: Miniscript.Context = .p2wsh) -> String {
        var source = template
        for i in (0...20).reversed() {
            let key = keys[i]
            source = source.replacing("K\(i)", with: context == .p2wsh ? key.compressedData!.hex : key.xOnlyData.hex)
        }
        return source.replacing("H)", with: String(repeating: "ab", count: 32) + ")")
    }

    static func compile(_ policy: String, _ context: Miniscript.Context = .p2wsh) throws -> Miniscript {
        try Policy(source(policy, context)).compile(context: context)
    }

    /// rust-miniscript's `compile_misc` and `compile_and_n_dissat_cost` expectations.
    @Test(arguments: [
        ("pk(K0)", "pk(K0)"),
        (
            "or(127@thresh(3,pk(K0),pk(K1),pk(K2),pk(K3),pk(K4)),1@and(older(10000),thresh(2,pk(K5),pk(K6),pk(K7))))",
            "or_d(multi(3,K0,K1,K2,K3,K4),and_v(v:thresh(2,c:pk_h(K5),ac:pk_h(K6),ac:pk_h(K7)),older(10000)))"
        ),
        ("and(older(10000),thresh(2,pk(K5),pk(K6),pk(K7)))", "and_v(v:multi(2,K5,K6,K7),older(10000))"),
        (
            "thresh(4,and(or(1@pk(K0),1@pk(K1)),sha256(H)),pk(K2),pk(K3),pk(K4),pk(K5))",
            "thresh(4,and_n(or_b(pk(K0),s:pk(K1)),sha256(H)),s:pk(K2),s:pk(K3),s:pk(K4),s:pk(K5))"
        ),
    ])
    func compilesLikeRustMiniscript(_ policy: String, _ expected: String) throws {
        let compiled = try Self.compile(policy)
        #expect(compiled == (try Miniscript(Self.source(expected))), "\(compiled)")
    }

    /// rust-miniscript's `compile_tr_thresh`.
    @Test func tapscriptThresholds() throws {
        #expect(
            try Self.compile("thresh(1,pk(K1),pk(K2),pk(K3))", .tapscript)
                == (try Miniscript(Self.source("multi_a(1,K1,K2,K3)", .tapscript), context: .tapscript)))
        #expect(
            try Self.compile("thresh(2,pk(K1),pk(K2),pk(K3))", .tapscript)
                == (try Miniscript(Self.source("multi_a(2,K1,K2,K3)", .tapscript), context: .tapscript)))
        let all = try Miniscript(
            Self.source("and_v(v:and_v(vc:pk_k(K1),c:pk_k(K2)),c:pk_k(K3))", .tapscript), context: .tapscript)
        #expect(try Self.compile("thresh(3,pk(K1),pk(K2),pk(K3))", .tapscript) == all)
    }

    /// rust-miniscript's `compile_thresh`.
    @Test func thresholds() throws {
        let four = (0..<4).map { "pk(K\($0))" }.joined(separator: ",")
        for k in 1..<4 {
            let expected = try Miniscript(Self.source("multi(\(k),K0,K1,K2,K3)"))
            #expect(try Self.compile("thresh(\(k),\(four))") == expected)
        }
        let all = (0...20).map { "pk(K\($0))" }.joined(separator: ",")
        #expect(try Self.compile("thresh(21,\(all))").resources.scriptSize == 21 * (1 + 33 + 1))
        for k in [10, 15] {
            let expected = "thresh(\(k),pk(K0)," + (1...20).map { "s:pk(K\($0))" }.joined(separator: ",") + ")"
            #expect(try Self.compile("thresh(\(k),\(all))") == (try Miniscript(Self.source(expected))))
        }
    }

    /// rust-miniscript's `compile_q` cost, which it computes for Tapscript.
    @Test func expectedCost() throws {
        var compiler = PolicyCompiler(context: .tapscript)
        let policy = try Policy(Self.source("or(1@and(pk(K0),pk(K1)),127@pk(K2))", .tapscript))
        let candidate = compiler.best(policy, type: .B, satisfaction: 1, dissatisfaction: nil)
        let best = try #require(candidate)
        #expect(best.cost(1, nil) == 87.0 + 67.0390625)
        // The size estimate is the compiled script's.
        #expect(best.size == (try Miniscript(desugared: best.node, context: .tapscript)).resources.scriptSize)
    }

    // MARK: Every compilation

    static let corpus = [
        "pk(K0)", "and(pk(K0),pk(K1))", "or(pk(K0),pk(K1))", "or(9@pk(K0),1@and(pk(K1),older(144)))",
        "and(pk(K0),or(99@pk(K1),1@older(12960)))", "thresh(2,pk(K0),pk(K1),sha256(H))",
        "or(and(pk(K0),after(500000)),and(pk(K1),sha256(H)))", "thresh(2,pk(K0),and(pk(K1),older(10)),pk(K2))",
        "and(thresh(1,pk(K0),pk(K1)),or(3@pk(K2),1@hash160(\(String(repeating: "cd", count: 20)))))",
        "or(1@and(pk(K0),pk(K1)),127@pk(K2))", "and(or(pk(K0),older(10)),pk(K1))",
    ]

    /// Compiled expressions are sane, mean what the policy means, have the estimated size, and can be spent.
    @Test(arguments: [Miniscript.Context.p2wsh, .tapscript])
    func compilations(_ context: Miniscript.Context) throws {
        for template in Self.corpus {
            let policy = try Policy(Self.source(template, context))
            let compiled = try policy.compile(context: context)
            #expect(compiled.isSane, "\(template): \(compiled)")
            #expect(try compiled.lifted().sorted == policy.lifted.sorted, "\(template): \(compiled)")
            var compiler = PolicyCompiler(context: context)
            let size = compiler.best(policy, type: .B, satisfaction: 1, dissatisfaction: nil)?.size
            #expect(size == compiled.resources.scriptSize, "\(template)")
            let satisfier = AnalysisTests.Everything()
            #expect(throws: Never.self, "\(template)") { try compiled.satisfaction(using: satisfier) }
        }
    }

    // MARK: Errors

    @Test(arguments: [
        ("and(pk(K0),pk(K0))", PolicyError.duplicateKey), ("after(9)", .noSignatureRequired),
        ("thresh(2,after(9),after(9),pk(K0))", .noSignatureRequired), ("or(pk(K0),older(10))", .noSignatureRequired),
        ("and(pk(K0),or(after(9),after(9)))", .noNonMalleableCompilation),
    ])
    func compileErrors(_ template: String, _ error: PolicyError) throws {
        let policy = try Policy(Self.source(template))
        #expect(throws: error) { try policy.compile() }
    }

    /// As deep as policies parse: the compiler and the analyses don't recurse that deep on the small stacks of test
    /// threads.
    ///
    /// Native-only: WebAssembly's call stack forces a much lower parse depth limit (see `PolicyParser.maxDepth`),
    /// so depth-256 behavior isn't defined there.
    #if !arch(wasm32)
        @Test func deepPolicies() throws {
            let keys = (0..<257).map { _ in SecretKey().publicKey.xOnlyData.hex }
            func chain(_ n: Int) -> String { keys[1..<n].reduce("pk(\(keys[0]))") { "and(\($0),pk(\($1)))" } }
            let deepestValid = 256
            let policy = try Policy(chain(deepestValid))
            #expect(try Policy(policy.description) == policy)
            let miniscript = try policy.compile(context: .tapscript)
            #expect(try miniscript.lifted() == policy.lifted.normalized)
            #expect(policy.lifted.minimumKeys == deepestValid)
            #expect {
                try policy.compile()
            } throws: { error in
                if case .limitsExceeded(let issues) = error as? PolicyError, case .scriptTooLarge = issues.first {
                    true
                } else {
                    false
                }
            }
            #expect(throws: PolicyError.tooDeep) { try Policy(chain(deepestValid + 1)) }
        }
    #endif

    @Test(arguments: [
        ("or(0@pk(K0),1@pk(K1))", PolicyError.invalidArgument), ("and(pk(K0))", .invalidSyntax),
        ("thresh(0,pk(K0))", .invalidArgument), ("thresh(3,pk(K0),pk(K1))", .invalidArgument),
        ("older(0)", .invalidArgument), ("after(2147483648)", .invalidArgument), ("sha256(abcd)", .invalidArgument),
        ("foo(1)", .invalidSyntax), ("pk(K0)x", .invalidSyntax), ("pk()", .invalidSyntax),
        ("and(after(10),after(500000000))", .timelockMixing),
        ("thresh(2,older(10),older(4194305),pk(K0))", .timelockMixing),
    ])
    func parseErrors(_ template: String, _ error: PolicyError) {
        #expect(throws: error) { try Policy(Self.source(template)) }
    }

    @Test func policiesPrintAndParseBack() throws {
        for template in Self.corpus + ["UNSATISFIABLE", "TRIVIAL", "thresh(1,pk(K0),hash256(H))"] {
            let policy = try Policy(Self.source(template))
            #expect(try Policy(policy.description) == policy)
        }
        // Mixed heights and times are fine in different branches.
        #expect(throws: Never.self) {
            try Policy("or(and(pk(\(Self.source("K0"))),after(9)),and(pk(\(Self.source("K1"))),after(1000000000)))")
        }
        #expect(
            try Policy(Self.source("or( pk(K0) , pk(K1) )")) == .or(.key(Self.source("K0")), .key(Self.source("K1"))))
    }

    // MARK: Lifting

    @Test func liftsLikeRustMiniscript() throws {
        let lifted = try Miniscript(Self.source("andor(multi(1,K0),older(42),c:pk_k(K1))")).lifted()
        #expect(lifted == .thresh(1, [.thresh(2, [.key(Self.source("K0")), .older(42)]), .key(Self.source("K1"))]))
        #expect("\(lifted)" == Self.source("or(and(pk(K0),older(42)),pk(K1))"))
    }

    @Test func normalization() throws {
        let a = SemanticPolicy.key("A")
        let b = SemanticPolicy.key("B")
        let c = SemanticPolicy.key("C")
        #expect(SemanticPolicy.thresh(1, [.thresh(1, [a, b]), c]).normalized == .thresh(1, [a, b, c]))
        #expect(SemanticPolicy.thresh(2, [.thresh(2, [a, b]), c]).normalized == .thresh(3, [a, b, c]))
        #expect(SemanticPolicy.thresh(2, [a, .trivial, b]).normalized == .thresh(1, [a, b]))
        #expect(SemanticPolicy.thresh(2, [a, .unsatisfiable, b]).normalized == .thresh(2, [a, b]))
        #expect(SemanticPolicy.thresh(1, [.trivial, a]).normalized == .trivial)
        #expect(SemanticPolicy.thresh(2, [.unsatisfiable, a]).normalized == .unsatisfiable)
        #expect(
            SemanticPolicy.thresh(2, [.thresh(1, [a, b]), c, a]).normalized == .thresh(2, [.thresh(1, [a, b]), c, a]))
        #expect(Policy.and(.trivial, .key("A")).lifted == a)
    }

    @Test func analysis() throws {
        let policy = try Policy(Self.source("or(thresh(2,pk(K0),pk(K1),pk(K2)),and(pk(K3),older(144)))")).lifted
        #expect(policy.keys.count == 4)
        #expect(policy.minimumKeys == 1)
        #expect(policy.relativeTimelocks == [144])
        #expect(policy.absoluteTimelocks.isEmpty)
        // Before 144 blocks, only the multisig is left.
        #expect(
            policy.at(sequence: .init(locktimeBlocks: 143)!)
                == (try Policy(Self.source("thresh(2,pk(K0),pk(K1),pk(K2))")).lifted))
        #expect(policy.at(sequence: .init(locktimeBlocks: 144)!) == policy)
        #expect(SemanticPolicy.after(100).at(locktime: .init(rawValue: 99)!) == .unsatisfiable)
        #expect(SemanticPolicy.unsatisfiable.minimumKeys == nil)
    }

    @Test func liftingErrors() throws {
        #expect(throws: PolicyError.timelockMixing) { try Miniscript("and_v(v:after(1),after(500000000))").lifted() }
        let hash = String(repeating: "ab", count: 20)
        #expect(throws: PolicyError.rawKeyHash) {
            try Miniscript("expr_raw_pkh(\(hash))", allowRawKeyHashes: true).lifted()
        }
    }

    // MARK: Raw key hashes

    @Test func rawKeyHashes() throws {
        let secret = SatisfactionTests.secrets[1]
        let key = secret.publicKey.compressedData!
        let script = Script(try Miniscript("pkh(\(key.hex))").compiled)
        let hash = [UInt8](Hash160.hash(data: key))
        #expect(throws: ParseError.unknownKeyHash(hash)) { try Miniscript(decoding: script) }
        let raw = try Miniscript(decoding: script, allowRawKeyHashes: true)
        #expect(raw.description == "expr_raw_pkh(\(hash.hex))")
        #expect(throws: ParseError.rawKeyHashNotAllowed) { try Miniscript(raw.description) }
        #expect(try Miniscript(raw.description, allowRawKeyHashes: true) == raw)
        // A satisfier that knows the key spends it.
        try SatisfactionTests.spend(raw, .init(signers: [secret]))
        #expect(throws: SatisfactionError.unavailable) { try raw.satisfaction(using: Satisfier()) }
    }
}
