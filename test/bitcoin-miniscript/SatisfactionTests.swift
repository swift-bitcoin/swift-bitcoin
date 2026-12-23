import BitcoinBase
import BitcoinCrypto
import Testing

@testable import BitcoinMiniscript

/// Satisfactions are checked by spending a P2WSH output with them and running the script interpreter, with the
/// standard policy flags (minimal `IF` arguments, empty failing signatures, a null `CHECKMULTISIG` dummy and so on).
struct SatisfactionTests {
    static let secrets = (0...9).map { _ in SecretKey() }
    static let preimage = [UInt8](repeating: 0x5a, count: 32)

    /// `K1`… for keys of `secrets`, and the hashes of `preimage` for `sha256(H)`, `hash256(H)`, `ripemd160(h)` and
    /// `hash160(h)`.
    static func source(_ template: String) -> String {
        var source = template
        for i in (1...9).reversed() { source = source.replacing("K\(i)", with: secrets[i].publicKey.compressedData!.hex) }
        for (name, function) in [
            ("sha256(H)", Miniscript.HashFunction.sha256), ("hash256(H)", .hash256), ("ripemd160(h)", .ripemd160),
            ("hash160(h)", .hash160),
        ] {
            source = source.replacing(name, with: "\(name.prefix { $0 != "(" })(\(function.hash(preimage).hex))")
        }
        return source
    }

    struct Spend {
        var signers: [SecretKey] = []
        var preimages: [[UInt8]] = []
        /// The input's sequence; the default disables relative locks without finalizing the input.
        var sequence = 0xffff_fffe
        var lockTime = 0
        var allowMalleable = false
    }

    /// Satisfies `miniscript` for a transaction spending it and checks that the transaction verifies.
    @discardableResult
    static func spend(_ miniscript: Miniscript, _ spend: Spend) throws(SatisfactionError) -> Satisfaction {
        let witnessScript = Script(miniscript.evaluated)
        let prevout = TransactionOutput(value: 100_000, script: .payToWitnessScriptHash(witnessScript))
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [prevout])
        var tx = Transaction(
            version: .v2, locktime: Transaction.Locktime(rawValue: spend.lockTime)!,
            ins: [.init(outpoint: funding.outpoint(0), sequence: Transaction.Input.Sequence(rawValue: spend.sequence)!)],
            outs: [.init(value: 90_000, script: .payToWitnessScriptHash(witnessScript))])
        let sighash = try! tx.segwitSignatureHash(
            input: 0, sighashType: .all, scriptCode: witnessScript, prevout: prevout
        )
        var signatures = [PublicKey: [UInt8]]()
        for secret in spend.signers {
            signatures[secret.publicKey] =
                ECDSASignature.Extended(secret.ecdsaSignature(forHash: sighash), sighashType: .all).serialized
        }
        let satisfier = Satisfier(
            signatures: signatures, preimages: spend.preimages, sequence: spend.sequence, lockTime: spend.lockTime)
        let satisfaction = try miniscript.satisfaction(using: satisfier, allowMalleable: spend.allowMalleable)
        tx.ins[0].witness = .init(satisfaction.witness + [witnessScript.data])
        #expect(throws: Never.self, "\(miniscript)") { try tx.verifyScripts(prevouts: [prevout]) }
        return satisfaction
    }

    static func miniscript(_ template: String) throws -> Miniscript { try Miniscript(source(template)) }

    let a = Self.secrets[1], b = Self.secrets[2], c = Self.secrets[3]

    @Test func singleKey() throws {
        let pk = try Self.miniscript("pk(K1)")
        let satisfaction = try Self.spend(pk, .init(signers: [a]))
        #expect(satisfaction.witness.count == 1)
        #expect(satisfaction.hasSignature && !satisfaction.isMalleable && satisfaction.isComplete)
        #expect(throws: SatisfactionError.unavailable) { try Self.spend(pk, .init(signers: [b])) }
    }

    @Test func choosesAnAvailableBranch() throws {
        // Key A, or key B after 144 blocks.
        let exp = try Self.miniscript("or_d(pk(K1),and_v(v:pk(K2),older(144)))")
        try Self.spend(exp, .init(signers: [a]))
        try Self.spend(exp, .init(signers: [b], sequence: 144))
        #expect(throws: SatisfactionError.unavailable) { try Self.spend(exp, .init(signers: [b], sequence: 143)) }
        // Time-based locks don't satisfy height-based ones.
        #expect(throws: SatisfactionError.unavailable) {
            try Self.spend(exp, .init(signers: [b], sequence: 144 | MiniscriptProperties.sequenceLocktimeTypeFlag))
        }
    }

    @Test func prefersTheSmallerWitness() throws {
        let exp = try Self.miniscript("or_i(pkh(K1),pk(K2))")
        let both = try Self.spend(exp, .init(signers: [a, b]))
        // pk(B): its signature and the empty element selecting it, rather than a signature and a key.
        #expect(both.witness.count == 2 && both.witness[1] == [])
        let onlyA = try Self.spend(exp, .init(signers: [a]))
        #expect(onlyA.witness.count == 3 && onlyA.witness[2] == [1])
    }

    @Test func multisigOrdersSignaturesLikeTheKeys() throws {
        let exp = try Self.miniscript("multi(2,K1,K2,K3)")
        let satisfaction = try Self.spend(exp, .init(signers: [c, a]))
        // The CHECKMULTISIG dummy, then the signatures in key order.
        #expect(satisfaction.witness.count == 3 && satisfaction.witness[0] == [])
        #expect(throws: SatisfactionError.unavailable) { try Self.spend(exp, .init(signers: [b])) }
    }

    @Test func multiAPutsTheFirstKeysSignatureOnTop() throws {
        let keys = [a, b, c].map(\.publicKey)
        let exp = try Miniscript("multi_a(2,\(keys.map { $0.xOnlyData.hex }.joined(separator: ",")))", context: .tapscript)
        let satisfier = Satisfier(signatures: [keys[0]: [0xa], keys[2]: [0xc]])
        // CHECKSIG for the first key runs first, so its signature is on top; B gets an empty element.
        #expect(try exp.satisfaction(using: satisfier).witness == [[0xc], [], [0xa]])
    }

    @Test func tapscriptKeysMatchByXOnlyEncoding() throws {
        // Whatever the parity of the signer's key, the expression only names its x coordinate.
        var odd = SecretKey().publicKey
        while odd.compressedData!.first != 0x03 { odd = SecretKey().publicKey }
        let exp = try Miniscript("pk(\(odd.xOnlyData.hex))", context: .tapscript)
        #expect(try exp.satisfaction(using: Satisfier(signatures: [odd: [1]])).witness == [[1]])
        // In P2WSH the parity is part of the key.
        let evenTwin = try #require(PublicKey(xOnly: Array(odd.xOnlyData)))
        let wsh = try Miniscript("pk(\(evenTwin.compressedData!.hex))")
        #expect(throws: SatisfactionError.unavailable) { try wsh.satisfaction(using: Satisfier(signatures: [odd: [1]])) }
    }

    @Test func thresholdsAndTimelocks() throws {
        let exp = try Self.miniscript("thresh(2,pk(K1),s:pk(K2),sln:older(10))")
        try Self.spend(exp, .init(signers: [a, b]))
        try Self.spend(exp, .init(signers: [b], sequence: 10))
        #expect(throws: SatisfactionError.unavailable) { try Self.spend(exp, .init(signers: [c], sequence: 10)) }

        let after = try Self.miniscript("and_v(v:pk(K1),after(100))")
        try Self.spend(after, .init(signers: [a], lockTime: 100))
        #expect(throws: SatisfactionError.unavailable) { try Self.spend(after, .init(signers: [a], lockTime: 99)) }
    }

    @Test func hashPreimages() throws {
        for template in ["and_v(v:sha256(H),pk(K1))", "and_v(v:hash160(h),pk(K1))", "andor(pk(K1),ripemd160(h),pk(K2))"] {
            let exp = try Self.miniscript(template)
            try Self.spend(exp, .init(signers: [a], preimages: [Self.preimage]))
            #expect(throws: SatisfactionError.unavailable, "\(template)") { try Self.spend(exp, .init(signers: [a])) }
        }
    }

    @Test func refusesMalleableSatisfactionsUnlessAllowed() throws {
        // Without a signature, anyone could take the timelock branch.
        let exp = try Self.miniscript("or_i(pk(K1),older(10))")
        #expect(throws: SatisfactionError.malleable) { try Self.spend(exp, .init(sequence: 10)) }
        let satisfaction = try Self.spend(exp, .init(sequence: 10, allowMalleable: true))
        #expect(!satisfaction.hasSignature)
        // Before the timelock, the signature satisfies it non-malleably.
        #expect(try Self.spend(exp, .init(signers: [a])).hasSignature)
        // After it, even with the signature: anyone could replace the witness with the timelock branch.
        #expect(throws: SatisfactionError.malleable) { try Self.spend(exp, .init(signers: [a], sequence: 10)) }
    }

    @Test func possibleSignaturesEstimateTheWitnessSize() throws {
        let exp = try Self.miniscript("and_v(v:pk(K1),pk(K2))")
        struct Estimator: MiniscriptSatisfier {
            func signature(for key: PublicKey, in context: Miniscript.Context) -> Availability<[UInt8]> {
                .maybe([UInt8](repeating: 0, count: 72))
            }
        }
        let estimate = try exp.satisfaction(using: Estimator())
        #expect(!estimate.isComplete)
        #expect(estimate.size == 2 * 73)
    }

    @Test func dslExpressions() throws {
        let exp = P2WSH.miniscript(OrD(PK(a.publicKey), AndV(V∶PK(b.publicKey), Older(144))))
        let satisfier = Satisfier(signatures: [b.publicKey: [1, 2, 3]], sequence: 144)
        #expect(try exp.satisfaction(using: satisfier) == Miniscript(exp.description).satisfaction(using: satisfier))
    }

    /// Bitcoin Core's vectors, with every key and preimage available and height-based timelocks satisfied: whenever a
    /// satisfaction is found, it must spend.
    @Test func vectorsSpend() throws {
        var spent = 0
        for vector in SanityTests.validity + SanityTests.generated
        where vector.mode.contains(.valid) && !vector.mode.contains(.p2wshInvalid) {
            let exp = try Self.miniscript(vector.miniscript)
            let olders = Self.numbers("older", in: exp.description).filter { $0 & (1 << 22) == 0 }
            let afters = Self.numbers("after", in: exp.description).filter { $0 < 500_000_000 }
            // Signing is the slow part: only sign with the keys the expression uses.
            let source = exp.description
            let signers = Self.secrets.filter { source.contains($0.publicKey.compressedData!.hex) }
            let spend = Spend(
                signers: signers, preimages: [Self.preimage], sequence: olders.max() ?? 0xffff_fffe,
                lockTime: afters.max() ?? 0, allowMalleable: true)
            if (try? Self.spend(exp, spend)) != nil { spent += 1 }
        }
        #expect(spent >= 50)
    }

    static func numbers(_ fragment: String, in source: String) -> [Int] {
        source.split(separator: "\(fragment)(").dropFirst().compactMap { Int($0.prefix { $0.isNumber }) }
    }
}
