import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// Data-driven script verification tests using Bitcoin Core's `script_assets_test.json`.
///
/// Mirrors Core's `src/test/script_assets_tests.cpp`: verifies only the selected input and checks
/// consensus-flag monotonicity (success on flag subsets / when `final`, failure on flag supersets).
///
/// The file is not bundled (it's large and lives in bitcoin-core/qa-assets). To run:
///
/// ```sh
/// curl -L -o /tmp/script_assets_test.json \
///   https://raw.githubusercontent.com/bitcoin-core/qa-assets/refs/heads/main/unit_test_data/script_assets_test.json
/// SCRIPT_ASSETS_TEST_JSON=/tmp/script_assets_test.json swift test --filter BitcoinCoreScriptAssetsTests
/// ```
///
/// If the file is not present, the test is skipped.
struct BitcoinCoreScriptAssetsTests {
    /// Consensus flags varied by Core's `AllConsensusFlags()`.
    private static let consensusFlagMask: ScriptConfig = [
        .payToScriptHash, .strictDER, .nullDummy, .checkLocktimeVerify, .checkSequenceVerify, .witness, .taproot,
    ]

    /// All valid consensus-flag combinations, matching Core's `ALL_CONSENSUS_FLAGS`.
    private static let allConsensusFlags: [ScriptConfig] = {
        var ret = [ScriptConfig]()
        for i in 0..<128 {
            var flag = ScriptConfig([])
            if i & 1 != 0 { flag.insert(.payToScriptHash) }
            if i & 2 != 0 { flag.insert(.strictDER) }
            if i & 4 != 0 { flag.insert(.nullDummy) }
            if i & 8 != 0 { flag.insert(.checkLocktimeVerify) }
            if i & 16 != 0 { flag.insert(.checkSequenceVerify) }
            if i & 32 != 0 { flag.insert(.witness) }
            if i & 64 != 0 { flag.insert(.taproot) }
            // WITNESS requires P2SH; TAPROOT requires WITNESS.
            if flag.contains(.witness), !flag.contains(.payToScriptHash) { continue }
            if flag.contains(.taproot), !flag.contains(.witness) { continue }
            ret.append(flag)
        }
        return ret
    }()

    @Test("Bitcoin Core script_assets_test.json")
    func scriptAssets() throws {
        guard let path = ProcessInfo.processInfo.environment["SCRIPT_ASSETS_TEST_JSON"], !path.isEmpty else {
            // No local copy configured; skip.
            return
        }
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            Issue.record("SCRIPT_ASSETS_TEST_JSON is set but file does not exist: \(path)")
            return
        }

        let data = try Data(contentsOf: url)
        let objects = try #require(JSONSerialization.jsonObject(with: data) as? [[String: Any]])

        for (i, object) in objects.enumerated() {
            let comment = (object["comment"] as? String) ?? "#\(i)"
            guard let txHex = object["tx"] as? String,
                let prevoutHexes = object["prevouts"] as? [String],
                let index = object["index"] as? Int,
                let flagsString = object["flags"] as? String
            else {
                Issue.record("Malformed script_assets_test.json entry at \(i)")
                continue
            }
            let success = object["success"] as? [String: Any]
            let failure = object["failure"] as? [String: Any]
            let isFinal = (object["final"] as? Bool) ?? false
            guard success != nil || failure != nil else {
                Issue.record("script_assets_test.json entry has no success/failure at \(i): \(comment)")
                continue
            }

            let tx = try Transaction([UInt8](hex: txHex)!)
            let prevouts = try prevoutHexes.map { hex in
                try TransactionOutput([UInt8](hex: hex)!)
            }
            #expect(prevouts.count == tx.ins.count, "prevout count mismatch at \(i): \(comment)")
            #expect(index < tx.ins.count, "input index out of range at \(i): \(comment)")

            let testFlags = Self.config(for: flagsString).intersection(Self.consensusFlagMask)

            if let success {
                var successTx = tx
                try Self.applySpending(success, to: &successTx, input: index)
                for flags in Self.allConsensusFlags {
                    // "final": true tests are valid for all flags. Others are only valid with flags that are
                    // a subset of test_flags.
                    if isFinal || testFlags.isSuperset(of: flags) {
                        #expect(throws: Never.self, "success case failed at \(i) flags=\(flags): \(comment)") {
                            try Self.verifyInput(index, of: successTx, prevouts: prevouts, config: flags)
                        }
                    }
                }
            }

            if let failure {
                var failureTx = tx
                try Self.applySpending(failure, to: &failureTx, input: index)
                for flags in Self.allConsensusFlags {
                    // If a test is supposed to fail with test_flags, it should also fail with any superset thereof.
                    if flags.isSuperset(of: testFlags) {
                        #expect(
                            throws: (any Error).self,
                            "failure case unexpectedly passed at \(i) flags=\(flags): \(comment)"
                        ) {
                            try Self.verifyInput(index, of: failureTx, prevouts: prevouts, config: flags)
                        }
                    }
                }
            }
        }
    }

    private static func verifyInput(
        _ index: Int, of tx: Transaction, prevouts: [TransactionOutput], config: ScriptConfig
    ) throws {
        var runtime = ScriptRuntime(config, tx: tx, prevouts: prevouts)
        runtime.input = index
        try tx.verifyScript(&runtime)
    }

    private static func applySpending(_ spending: [String: Any], to tx: inout Transaction, input index: Int) throws {
        if let scriptSigHex = spending["scriptSig"] as? String, let bytes = [UInt8](hex: scriptSigHex) {
            tx.ins[index].script = try Script(bytes)
        }
        if let witnessHexes = spending["witness"] as? [String] {
            let elements = witnessHexes.compactMap { [UInt8](hex: $0) }
            tx.ins[index].witness = Transaction.Witness(elements)
        }
    }

    /// Maps Core flag names to this package's ScriptConfig (consensus flags used by this test).
    private static func config(for flags: String) -> ScriptConfig {
        var config = ScriptConfig([])
        for flag in flags.split(separator: ",") {
            switch flag {
            case "", "NONE": break
            case "P2SH": config.insert(.payToScriptHash)
            case "DERSIG": config.insert(.strictDER)
            case "NULLDUMMY": config.insert(.nullDummy)
            case "CHECKLOCKTIMEVERIFY": config.insert(.checkLocktimeVerify)
            case "CHECKSEQUENCEVERIFY": config.insert(.checkSequenceVerify)
            case "WITNESS": config.insert(.witness)
            case "TAPROOT": config.insert(.taproot)
            // Non-consensus flags may appear in the JSON; ignored for this consensus-flag matrix test.
            default: break
            }
        }
        return config
    }
}
