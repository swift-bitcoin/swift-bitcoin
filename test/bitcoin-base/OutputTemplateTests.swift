import BitcoinBase
import BitcoinCrypto
import Crypto
import Testing

/// ``Script/outputTemplate`` recognizes what the script builders make.
struct OutputTemplateTests {
    static let key = SecretKey().publicKey
    static let hash160 = [UInt8](Hash160.hash(data: key.compressedRepresentation))

    @Test("Each script builder's output has its template")
    func builders() throws {
        let key = Self.key
        let witnessScript: Script = [.constant(1)]
        #expect(Script.payToPubkey(key).outputTemplate == .payToPubkey(key.compressedRepresentation))
        #expect(Script.payToPubkeyHash(key).outputTemplate == .payToPubkeyHash(Self.hash160))
        #expect(
            Script.payToScriptHash(witnessScript).outputTemplate
                == .payToScriptHash([UInt8](Hash160.hash(data: witnessScript.serialized))))
        #expect(Script.payToWitnessPubkeyHash(key).outputTemplate == .payToWitnessPubkeyHash(Self.hash160))
        #expect(
            Script.payToWitnessScriptHash(witnessScript).outputTemplate
                == .payToWitnessScriptHash([UInt8](SHA256.hash(data: witnessScript.serialized))))
        let multisig = try #require(Script.payToMultisig(2, of: key, SecretKey().publicKey))
        guard case .payToMultisig(let threshold, let keys) = multisig.outputTemplate else {
            Issue.record("Not a multisig: \(multisig.outputTemplate)")
            return
        }
        #expect(threshold == 2)
        #expect(keys.first == key.compressedRepresentation)
        #expect(Script.dataCarrier("hello").outputTemplate == .nullData)
        guard case .payToTaproot(let outputKey) = Script.payToTaproot(internalKey: key).outputTemplate else {
            Issue.record("Not taproot")
            return
        }
        #expect(outputKey.count == 32)
    }

    @Test("Other witness programs and scripts")
    func others() {
        #expect(Script([.constant(1), .pushBytes(Script.anchorProgram)]).outputTemplate == .payToAnchor)
        let program = [UInt8](repeating: 1, count: 20)
        #expect(
            Script([.constant(2), .pushBytes(program)]).outputTemplate
                == .witnessUnknown(version: 2, program: program))
        #expect(Script([.zero, .pushBytes([UInt8](repeating: 1, count: 25))]).outputTemplate == .nonStandard)
        #expect(Script([.constant(1)]).outputTemplate == .nonStandard)
        #expect(Script.empty.outputTemplate == .nonStandard)
    }
}
