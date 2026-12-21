import BitcoinBase
import BitcoinCrypto
import Crypto
import Testing

@testable import BitcoinMiniscript

struct DecodingTests {
    static let keys = SanityTests.keys + [DSLTests.key]

    /// Decodes the script of `miniscript` and checks it is the same script.
    @discardableResult
    static func roundTrip(_ miniscript: Miniscript) throws -> Miniscript {
        let decoded = try Miniscript(decoding: Script(miniscript.evaluated), context: miniscript.context, keys: keys)
        #expect(decoded.evaluated == miniscript.evaluated, "\(miniscript)")
        #expect(decoded.properties.type == .B)
        // The decoded expression, written out, parses again to the same script.
        #expect(try Miniscript(decoded.description, context: decoded.context).evaluated == miniscript.evaluated)
        return decoded
    }

    @Test(arguments: [Miniscript.Context.p2wsh, .tapscript])
    func vectorsRoundTrip(_ context: Miniscript.Context) throws {
        var count = 0
        for vector in SanityTests.validity + SanityTests.generated where vector.mode.contains(.valid) {
            guard let miniscript = try? Miniscript(SanityTests.source(vector.miniscript, context), context: context)
            else { continue }
            try Self.roundTrip(miniscript)
            count += 1
        }
        // Most vectors are valid in both contexts (59 in P2WSH).
        #expect(count >= 45)
    }

    @Test func dslCorpusRoundTrips() throws {
        for exp in DSLTests.corpus {
            guard let exp = exp as? any ExpB else { continue }
            try Self.roundTrip(try Miniscript(exp.description, context: exp.context))
        }
    }

    @Test func decodesToTheCanonicalText() throws {
        let k1 = Self.keys[1].compressedData!.hex, k2 = Self.keys[2].compressedData!.hex
        for source in [
            "and_v(v:pk(\(k1)),or_d(pk(\(k2)),older(12960)))",
            "lltvln:after(1231488000)",
            "and_n(pk(\(k1)),pkh(\(k2)))",
            "thresh(2,pk(\(k1)),s:pk(\(k2)),sln:older(10))",
            "or_i(and_v(v:pkh(\(k1)),hash160(\(String(repeating: "ab", count: 20)))),older(1008))",
        ] {
            #expect(try Self.roundTrip(Miniscript(source)).description == source)
        }
        // `and_v` chains decode with `and_v` outermost.
        let chain = try Miniscript("and_v(and_v(v:pk(\(k1)),v:pk(\(k2))),older(1))")
        #expect(try Self.roundTrip(chain).description == "and_v(v:pk(\(k1)),and_v(v:pk(\(k2)),older(1)))")
    }

    @Test func tapscript() throws {
        let keys = Self.keys.prefix(3).map { $0.xOnlyData.hex }
        let source = "and_v(v:multi_a(2,\(keys.joined(separator: ","))),pk(\(keys[0])))"
        #expect(try Self.roundTrip(Miniscript(source, context: .tapscript)).description == source)
        // The same script is not P2WSH Miniscript: its keys are x-only.
        let script = Script(try Miniscript(source, context: .tapscript).evaluated)
        #expect(throws: ParseError.invalidScript) { try Miniscript(decoding: script) }
    }

    @Test func pkhNeedsItsKey() throws {
        let key = Self.keys[1]
        let script = Script(try Miniscript("pkh(\(key.compressedData!.hex))").evaluated)
        #expect(try Miniscript(decoding: script, keys: [Self.keys[2], key]).description == "pkh(\(key.compressedData!.hex))")
        let hash = [UInt8](Hash160.hash(data: key.compressedData!))
        #expect(throws: ParseError.unknownKeyHash(hash)) { try Miniscript(decoding: script) }
    }

    @Test func rejectsNonCanonicalScripts() throws {
        let key = Self.keys[1].compressedData!
        let pk: [Script.Operation] = [.pushBytes(key), .checkSig]
        for ops: [Script.Operation] in [
            // A VERIFY that should be merged into CHECKSIGVERIFY (from Bitcoin Core's tests).
            pk + [.verify, .constant(1)],
            // A non-minimal push.
            [.pushBytes(key), .checkSigVerify, .pushBytes([1]), .checkSequenceVerify],
            // multi_a without keys (from Bitcoin Core's tests).
            [.checkSig, .constant(1), .numEqual],
            // Leftover operations.
            [.constant(1)] + pk,
            [.dup] + pk,
            [.else, .constant(1), .endIf],
            [],
        ] {
            #expect(throws: ParseError.self, "\(ops)") { try Miniscript(decoding: Script(ops)) }
        }
        // Valid Miniscript, but not of type B.
        #expect(throws: ParseError.invalidTopLevelType) { try Miniscript(decoding: Script([.pushBytes(key)])) }
        // The canonical forms decode.
        let canonical: [Script.Operation] = [.pushBytes(key), .checkSigVerify, .constant(1)]
        #expect(try Miniscript(decoding: Script(canonical)).description == "tv:pk(\(key.hex))")
        let older: [Script.Operation] = [.pushBytes(key), .checkSigVerify, .constant(1), .checkSequenceVerify]
        #expect(try Miniscript(decoding: Script(older)).description == "and_v(v:pk(\(key.hex)),older(1))")
    }

    @Test func deepScripts() throws {
        let depth = 20_000
        let key = Self.keys[1].xOnlyData
        let ops: [Script.Operation] = [.pushBytes(Array(key)), .checkSig] + Array(repeating: .zeroNotEqual, count: depth)
        let decoded = try Miniscript(decoding: Script(ops), context: .tapscript)
        #expect(decoded.evaluated == ops)
        // An invalid script deep inside.
        #expect(throws: ParseError.self) { try Miniscript(decoding: Script([.swap] + ops)) }
    }
}
