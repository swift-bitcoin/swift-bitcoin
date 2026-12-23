import BitcoinBase
import BitcoinCrypto
import BitcoinMiniscriptCore
import Testing

@testable import BitcoinMiniscript

/// Malleability, sanity and resource-limit test vectors from Bitcoin Core (`src/test/miniscript_tests.cpp`).
///
/// Keys (`K1`…) and hashes (`H` for 32 bytes, `h` for 20 bytes) are placeholders: none of the checked values depend
/// on them.
struct SanityTests {
    struct Mode: OptionSet, CustomTestStringConvertible {
        let rawValue: Int
        /// Valid in both contexts, unless `p2wshInvalid` or `tapscriptInvalid`.
        static let valid = Mode(rawValue: 1)
        static let nonMalleable = Mode(rawValue: 2)
        static let needsSignature = Mode(rawValue: 4)
        static let timelockMix = Mode(rawValue: 8)
        static let p2wshInvalid = Mode(rawValue: 16)
        static let tapscriptInvalid = Mode(rawValue: 32)
        static let invalid: Mode = []
        static let V: Mode = .valid, VN: Mode = [.valid, .nonMalleable], VNS: Mode = [.valid, .nonMalleable, .needsSignature]
        var testDescription: String { "\(rawValue)" }
    }

    struct Vector: Sendable, CustomTestStringConvertible {
        let miniscript: String
        let mode: Mode
        /// Operations counted towards the P2WSH limit, witness elements, and the largest stack while running.
        var resources: (ops: Int, witness: Int, stack: Int)? = nil
        var testDescription: String { miniscript }
    }

    static let keys = (0..<21).map { _ in SecretKey().publicKey }

    /// The Miniscript of `template` in `context`, with placeholders replaced.
    static func source(_ template: String, _ context: Miniscript.Context) -> String {
        var source = template
        for i in (1...9).reversed() {
            let key = keys[i]
            source = source.replacing("K\(i)", with: context == .p2wsh ? key.compressedData!.hex : key.xOnlyData.hex)
        }
        source = source.replacing("H)", with: String(repeating: "ab", count: 32) + ")")
        return source.replacing("h)", with: String(repeating: "cd", count: 20) + ")")
    }

    static let validity: [Vector] = [
        .init(miniscript: "l:older(1)", mode: .VN),
        .init(miniscript: "l:older(0)", mode: .invalid),
        .init(miniscript: "l:older(2147483647)", mode: .VN),
        .init(miniscript: "l:older(2147483648)", mode: .invalid),
        .init(miniscript: "u:after(1)", mode: .VN),
        .init(miniscript: "u:after(0)", mode: .invalid),
        .init(miniscript: "u:after(2147483647)", mode: .VN),
        .init(miniscript: "u:after(2147483648)", mode: .invalid),
        .init(miniscript: "andor(0,1,1)", mode: .VN),
        .init(miniscript: "andor(a:0,1,1)", mode: .invalid),
        .init(miniscript: "andor(0,a:1,a:1)", mode: .invalid),
        .init(miniscript: "andor(1,1,1)", mode: .invalid),
        .init(miniscript: "andor(n:or_i(0,after(1)),1,1)", mode: .V),
        .init(miniscript: "andor(or_i(0,after(1)),1,1)", mode: .invalid),
        .init(miniscript: "c:andor(0,pk_k(K1),pk_k(K2))", mode: .VNS),
        .init(miniscript: "t:andor(0,v:1,v:1)", mode: .VN),
        .init(miniscript: "and_v(v:1,1)", mode: .VN),
        .init(miniscript: "t:and_v(v:1,v:1)", mode: .VN),
        .init(miniscript: "c:and_v(v:1,pk_k(K2))", mode: .VNS),
        .init(miniscript: "and_v(1,1)", mode: .invalid),
        .init(miniscript: "and_v(pk_k(K3),1)", mode: .invalid),
        .init(miniscript: "and_v(v:1,a:1)", mode: .invalid),
        .init(miniscript: "and_b(1,a:1)", mode: .VN),
        .init(miniscript: "and_b(1,1)", mode: .invalid),
        .init(miniscript: "and_b(v:1,a:1)", mode: .invalid),
        .init(miniscript: "and_b(a:1,a:1)", mode: .invalid),
        .init(miniscript: "and_b(pk_k(K4),a:1)", mode: .invalid),
        .init(miniscript: "or_b(0,a:0)", mode: .VNS),
        .init(miniscript: "or_b(1,a:0)", mode: .invalid),
        .init(miniscript: "or_b(0,a:1)", mode: .invalid),
        .init(miniscript: "or_b(0,0)", mode: .invalid),
        .init(miniscript: "or_b(v:0,a:0)", mode: .invalid),
        .init(miniscript: "or_b(a:0,a:0)", mode: .invalid),
        .init(miniscript: "or_b(pk_k(K4),a:0)", mode: .invalid),
        .init(miniscript: "t:or_c(0,v:1)", mode: .VN),
        .init(miniscript: "t:or_c(a:0,v:1)", mode: .invalid),
        .init(miniscript: "t:or_c(1,v:1)", mode: .invalid),
        .init(miniscript: "t:or_c(n:or_i(0,after(1)),v:1)", mode: .V),
        .init(miniscript: "t:or_c(or_i(0,after(1)),v:1)", mode: .invalid),
        .init(miniscript: "t:or_c(0,1)", mode: .invalid),
        .init(miniscript: "or_d(0,1)", mode: .VN),
        .init(miniscript: "or_d(a:0,1)", mode: .invalid),
        .init(miniscript: "or_d(1,1)", mode: .invalid),
        .init(miniscript: "or_d(n:or_i(0,after(1)),1)", mode: .V),
        .init(miniscript: "or_d(or_i(0,after(1)),1)", mode: .invalid),
        .init(miniscript: "or_d(0,v:1)", mode: .invalid),
        .init(miniscript: "or_i(1,1)", mode: .V),
        .init(miniscript: "t:or_i(v:1,v:1)", mode: .V),
        .init(miniscript: "c:or_i(pk_k(K1),pk_k(K2))", mode: .VNS),
        .init(miniscript: "or_i(a:1,a:1)", mode: .invalid),
        .init(miniscript: "or_b(l:after(100),al:after(1000000000))", mode: .V),
        .init(miniscript: "and_b(after(100),a:after(1000000000))", mode: [.VN, .timelockMix]),
        .init(miniscript: "pk(K5)", mode: .VNS),
        .init(miniscript: "pkh(K5)", mode: .VNS),
        .init(miniscript: "thresh(2,c:pk_k(K5),altv:after(100))", mode: .VNS),
        .init(miniscript: "thresh(1,c:pk_k(K5),sc:pk_k(K6))", mode: .VNS),
        .init(miniscript: "thresh(3,c:pk_k(K5),sc:pk_k(K6))", mode: .invalid),
        .init(miniscript: "thresh(0,c:pk_k(K5),sc:pk_k(K6))", mode: .invalid),
        .init(miniscript: "thresh(2,ltv:after(1000000000),altv:after(100),a:pk(K5))", mode: [.VN, .timelockMix]),
        .init(miniscript: "thresh(1,c:pk_k(K5),altv:after(1000000000),altv:after(100))", mode: .V),
        // `d:` is `u` only in Tapscript.
        .init(
            miniscript: "thresh(3,c:pk_k(K1),sc:pk_k(K2),sc:pk_k(K3),sdv:older(32))", mode: [.VNS, .p2wshInvalid]),
    ]

    static let generated: [Vector] = [
        .init(miniscript: "lltvln:after(1231488000)", mode: .VN, resources: (12, 3, 3)),
        .init(
            miniscript: "uuj:and_v(v:multi(2,K1,K2),after(1231488000))", mode: [.VNS, .tapscriptInvalid],
            resources: (14, 5, 7)),
        .init(miniscript: "or_b(un:multi(2,K1,K2),al:older(16))", mode: [.V, .tapscriptInvalid], resources: (14, 5, 8)),
        .init(miniscript: "j:and_v(vdv:after(1567547623),older(2016))", mode: .VN, resources: (11, 1, 2)),
        .init(miniscript: "t:and_v(vu:hash256(H),v:sha256(H))", mode: .VN, resources: (12, 3, 4)),
        .init(
            miniscript: "t:andor(multi(3,K1,K2,K3),v:older(4194305),v:sha256(H))", mode: [.VN, .tapscriptInvalid],
            resources: (13, 5, 10)),
        .init(
            miniscript: "or_d(multi(1,K1),or_b(multi(3,K2,K3,K4),su:after(500000)))", mode: [.VN, .tapscriptInvalid],
            resources: (15, 7, 10)),
        .init(miniscript: "or_d(sha256(H),and_n(un:after(499999999),older(4194305)))", mode: .V, resources: (16, 1, 3)),
        .init(
            miniscript: "and_v(or_i(v:multi(2,K1,K2),v:multi(2,K3,K4)),sha256(H))", mode: [.VNS, .tapscriptInvalid],
            resources: (11, 5, 8)),
        .init(
            miniscript: "j:and_b(multi(2,K1,K2),s:or_i(older(1),older(4252898)))",
            mode: [.valid, .needsSignature, .tapscriptInvalid], resources: (14, 4, 8)),
        .init(miniscript: "and_b(older(16),s:or_d(sha256(H),n:after(1567547623)))", mode: .V, resources: (12, 1, 4)),
        .init(miniscript: "j:and_v(v:hash160(h),or_d(sha256(H),older(16)))", mode: .V, resources: (16, 2, 4)),
        .init(miniscript: "and_b(hash256(H),a:and_b(hash256(H),a:older(1)))", mode: .VN, resources: (15, 2, 4)),
        .init(
            miniscript: "thresh(2,multi(2,K1,K2),a:multi(1,K2),ac:pk_k(K3))", mode: [.VNS, .tapscriptInvalid],
            resources: (13, 6, 10)),
        .init(miniscript: "and_n(sha256(H),t:or_i(v:older(4252898),v:older(144)))", mode: .V, resources: (14, 2, 4)),
        .init(
            miniscript: "or_d(nd:and_v(v:older(4252898),v:older(4252898)),sha256(H))", mode: .V, resources: (15, 2, 3)),
        .init(
            miniscript: "c:and_v(or_c(sha256(H),v:multi(1,K1)),pk_k(K2))",
            mode: [.valid, .needsSignature, .tapscriptInvalid], resources: (8, 2, 4)),
        .init(
            miniscript: "c:and_v(or_c(multi(2,K1,K2),v:ripemd160(h)),pk_k(K3))", mode: [.VNS, .tapscriptInvalid],
            resources: (10, 5, 9)),
        .init(
            miniscript: "and_v(andor(hash256(H),v:hash256(H),v:older(50000)),after(499999999))", mode: .V,
            resources: (14, 2, 4)),
        .init(
            miniscript: "andor(hash256(H),j:and_v(v:hash160(h),older(4194305)),ripemd160(h))", mode: .V,
            resources: (20, 2, 4)),
        .init(miniscript: "or_i(c:and_v(v:after(500000),pk_k(K1)),sha256(H))", mode: .VN, resources: (10, 2, 3)),
        .init(miniscript: "thresh(2,c:pk_h(K1),s:sha256(H),a:hash160(h))", mode: .V, resources: (18, 4, 6)),
        .init(
            miniscript: "and_n(sha256(H),uc:and_v(v:older(144),pk_k(K1)))", mode: [.valid, .needsSignature],
            resources: (13, 3, 5)),
        .init(
            miniscript: "and_n(c:pk_k(K1),and_b(l:older(4252898),a:older(16)))", mode: [.VNS, .timelockMix],
            resources: (12, 2, 3)),
        .init(miniscript: "c:or_i(and_v(v:older(16),pk_h(K1)),pk_h(K2))", mode: .VNS, resources: (12, 3, 4)),
        .init(
            miniscript: "or_d(c:pk_h(K1),andor(c:pk_k(K2),older(2016),after(1567547623)))", mode: .VN,
            resources: (13, 3, 5)),
        .init(
            miniscript: "c:andor(ripemd160(h),pk_h(K1),and_v(v:hash256(H),pk_h(K2)))",
            mode: [.valid, .needsSignature], resources: (18, 3, 5)),
        .init(
            miniscript: "c:andor(u:ripemd160(h),pk_h(K1),or_i(pk_h(K2),pk_h(K3)))",
            mode: [.valid, .needsSignature], resources: (23, 4, 5)),
        .init(
            miniscript: "c:or_i(andor(c:pk_h(K1),pk_h(K2),pk_h(K3)),pk_k(K4))", mode: .VNS, resources: (17, 5, 6)),
        .init(
            miniscript: "thresh(1,c:pk_k(K1),altv:after(1000000000),altv:after(100))", mode: .V,
            resources: (18, 3, 4)),
        .init(
            miniscript: "thresh(2,c:pk_k(K1),ac:pk_k(K2),altv:after(1000000000),altv:after(100))",
            mode: [.VN, .timelockMix], resources: (22, 4, 5)),
        .init(
            miniscript: "and_v(v:multi_a(2,K1,K2),after(1231488000))", mode: [.VNS, .p2wshInvalid],
            resources: (4, 2, 3)),
        .init(miniscript: "thresh(2,dv:older(42),s:pk(K1),s:pk(K2))", mode: [.VNS, .p2wshInvalid], resources: (12, 3, 4)),
        // More than 20 keys in multi_a.
        .init(
            miniscript: "multi_a(1,\((1...9).map { "K\($0)" }.joined(separator: ",")),\(String(repeating: "K1,", count: 11))K2)",
            mode: [.VNS, .p2wshInvalid], resources: (22, 21, 22)),
    ]

    static func operations(_ miniscript: Miniscript) -> Int {
        miniscript.evaluated.count { !$0.isPush } + miniscript.properties.satisfaction!.multisigKeys
    }

    @Test(arguments: validity + generated, [Miniscript.Context.p2wsh, .tapscript])
    func vector(_ vector: Vector, context: Miniscript.Context) throws {
        let invalidHere =
            !vector.mode.contains(.valid) || (context == .p2wsh && vector.mode.contains(.p2wshInvalid))
            || (context == .tapscript && vector.mode.contains(.tapscriptInvalid))
        let source = Self.source(vector.miniscript, context)
        if invalidHere {
            #expect(throws: ParseError.self) { try Miniscript(source, context: context) }
            return
        }
        let miniscript = try Miniscript(source, context: context)
        let properties = miniscript.properties
        #expect(properties.isNonMalleable == vector.mode.contains(.nonMalleable), "m")
        #expect(properties.needsSignature == vector.mode.contains(.needsSignature), "s")
        #expect(properties.k == !vector.mode.contains(.timelockMix), "k")
        if let (ops, witness, stack) = vector.resources {
            let satisfaction = try #require(properties.satisfaction)
            #expect(Self.operations(miniscript) == ops, "ops")
            #expect(satisfaction.witness == witness, "witness elements")
            #expect(satisfaction.witness + satisfaction.peak == stack, "stack")
        }
    }

    // MARK: Sanity

    @Test func duplicateKeys() throws {
        let k = Self.source("K1", .p2wsh)
        let other = Self.source("K2", .p2wsh)
        for source in [
            "and_v(v:pk(\(k)),pk(\(k)))",
            "or_b(c:pk_k(\(k)),ac:pk_h(\(k)))",
            "or_i(and_b(pk(\(k)),s:pk(\(other))),and_b(older(1),s:pk(\(k))))",
            "thresh(2,pkh(\(k)),s:pk(\(other)),a:and_b(dv:older(1),s:pk(\(k))))",
        ] {
            #expect(try Miniscript(source).sanityIssues.contains(.duplicateKey), "\(source)")
        }
        #expect(try Miniscript("pk(\(k))").isSane)
        // Keys are compared regardless of hex case.
        #expect(try Miniscript("and_v(v:pk(\(k)),pk(\(k.uppercased())))").sanityIssues == [.duplicateKey])
    }

    @Test func multiCountsKeysAsOperations() throws {
        let multi = try Miniscript(Self.source("multi(1,K1,K2,K3)", .p2wsh))
        // 3 keys and CHECKMULTISIG; one signature and the dummy element.
        #expect(Self.operations(multi) == 4)
        #expect(multi.properties.satisfaction?.witness == 2)
    }

    @Test func insaneSubexpressionMakesTheWholeInsane() throws {
        let exp = try Miniscript("or_i(and_b(after(1),a:after(1000000000)),pk(\(Self.source("K1", .p2wsh))))")
        // Non-malleable (the `pk` branch is signed), but the timelock branch needs no signature and mixes kinds.
        #expect(exp.sanityIssues == [.noSignatureRequired, .timelockMixing])
    }

    /// `and_b(pk(K1),a:and_b(pk(K2),a:…pk(Kn)))`
    static func chainOfKeys(_ n: Int, _ context: Miniscript.Context) throws -> Miniscript {
        let keys = (0..<n).map { _ in SecretKey().publicKey }.map {
            context == .p2wsh ? $0.compressedData!.hex : $0.xOnlyData.hex
        }
        var source = "pk(\(keys[n - 1]))"
        for key in keys.dropLast().reversed() { source = "and_b(pk(\(key)),a:\(source))" }
        return try Miniscript(source, context: context)
    }

    @Test func p2wshLimits() throws {
        let ops = try Self.chainOfKeys(99, .p2wsh)
        #expect(Self.operations(ops) == 393)
        #expect(ops.sanityIssues.contains(.tooManyOperations(count: 393, limit: 201)))

        let witness = try Self.chainOfKeys(110, .p2wsh)
        #expect(witness.sanityIssues.contains(.tooManyWitnessElements(count: 110, limit: 100)))

        let size = try Self.chainOfKeys(200, .p2wsh)
        let scriptSize = Script(size.evaluated).binarySize
        #expect(scriptSize > 3600)
        #expect(size.sanityIssues.contains(.scriptTooLarge(size: scriptSize, limit: 3600)))

        // Tapscript has none of these limits.
        #expect(try Self.chainOfKeys(200, .tapscript).isSane)
    }

    /// `and_b(older(1),a:and_b(older(1),a:…pk(K)))`, where each `older(1)` leaves an element on the altstack.
    static func stackOfTimelocks(_ n: Int) throws -> Miniscript {
        var source = "pk(\(Self.source("K1", .tapscript)))"
        for _ in 0..<n { source = "and_b(older(1),a:\(source))" }
        return try Miniscript(source, context: .tapscript)
    }

    @Test func executionStackLimit() throws {
        let fits = try Self.stackOfTimelocks(998)
        #expect(Self.operations(fits) == 3993)
        #expect(fits.isSane)
        let tooLarge = try Self.stackOfTimelocks(999)
        #expect(tooLarge.sanityIssues == [.stackTooLarge(size: 1001, limit: 1000)])
    }

    /// Parsing, type checking, compiling and releasing don't recurse over the expression, so depth is bounded by
    /// memory, not by the (512 KB) stack of a test or concurrency thread. A recursive implementation overflowed it at
    /// a few dozen levels in debug builds.
    @Test func deepExpressions() throws {
        let depth = 20_000
        let key = Self.source("K1", .tapscript)
        let deep = try Miniscript(String(repeating: "n:", count: depth) + "pk(\(key))", context: .tapscript)
        #expect(deep.evaluated.count == depth + 2)
        #expect(deep.isSane)
        #expect(deep.description == String(repeating: "n", count: depth) + ":pk(\(key))")
        // An error deep inside releases the partly parsed expression too.
        let unclosed = String(repeating: "and_v(v:1,", count: depth) + "1" + String(repeating: ")", count: depth - 1)
        #expect(throws: ParseError.invalidFragmentArguments) { try Miniscript(unclosed) }
    }

    /// The same at a depth only a Tapscript of several hundred kilobytes reaches, through every operation on the tree:
    /// parsing, type checking, compiling, printing, sanity, satisfying and decoding.
    @Test(.tags(.expensive), .expensive)
    func veryDeepExpressions() throws {
        let depth = 200_000
        let key = Self.keys[1]
        let deep = try Miniscript(String(repeating: "n:", count: depth) + "pk(\(key.xOnlyData.hex))", context: .tapscript)
        #expect(deep.isSane)
        let satisfaction = try deep.satisfaction(using: Satisfier(signatures: [key: [1]]))
        #expect(satisfaction.witness == [[1]])
        let decoded = try Miniscript(decoding: Script(deep.evaluated), context: .tapscript)
        #expect(decoded.evaluated == deep.evaluated)
        #expect(decoded.description == deep.description)
    }

    @Test func tapscriptSizeLimitFollowsBitcoinCore() {
        #expect(MiniscriptProperties.maxTapscriptSize == 327_860)
    }

    @Test func dslAndParserAgree() throws {
        let key1 = Self.keys[1], key2 = Self.keys[2]
        let sane = P2WSH.miniscript(OrD(PK(key1), AndV(V∶PK(key2), Older(144))))
        #expect(sane.isSane)
        #expect(try Miniscript(sane.description).isSane)

        let duplicate = P2WSH.miniscript(AndV(V∶PK(key1), PK(key1)))
        #expect(duplicate.sanityIssues == [.duplicateKey])

        let malleable = P2WSH.miniscript(OrI(PK(key1), Older(144)))
        // Non-malleable: the timelock branch can't be stripped of anything, but it needs no signature.
        #expect(malleable.sanityIssues == [.noSignatureRequired])
        #expect(try Miniscript(malleable.description).sanityIssues == malleable.sanityIssues)
    }
}
