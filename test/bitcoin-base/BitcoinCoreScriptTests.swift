import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// Bitcoin Core's `src/test/data/script_tests.json`, the full data-driven script test suite (issue #70).
///
/// Each entry is `[witnessAndAmount]?, scriptSig, scriptPubKey, flags, expected_scripterror, comment?`, with
/// scripts in Core's `ParseScript` notation: bare decimal numbers (or `-1`) become `OP_0`–`OP_16` /
/// `OP_1NEGATE` or a minimal push, `0x…` tokens are raw script bytes, `'…'` tokens are pushed as data, and
/// opcode names work with or without the `OP_` prefix.
///
/// As in Core's `script_json_test`, each vector is evaluated as a crediting transaction paying the scriptPubKey,
/// spent by a transaction with the given scriptSig and witness; `CLEANSTACK` implies `P2SH` and `WITNESS`. The
/// seven taproot entries that auto-generate their control block and output use Core's test key 0 (32 bytes with
/// the last one set to 1).
///
/// The expected script error is compared only as success or failure: the error taxonomies of this package and
/// Core need not match one to one, while the accept/reject verdict is the consensus-relevant part.
struct BitcoinCoreScriptTests {
    /// The test vectors, parsed once. A parse failure means this port's notation parser is wrong, so it traps.
    private static let vectors: [Vector] = parseAll()

    @Test(
        "Bitcoin Core script tests",
        arguments: Self.vectors.enumerated().map { (offset: $0.offset, vector: $0.element) }
    )
    private func scriptTest(_ enumerated: (offset: Int, vector: Vector)) throws {
        let vector = enumerated.vector

        // Bitcoin Core's BuildCreditingTransaction: a coinbase input with two 0 pushes, paying scriptPubKey.
        let txCredit = Transaction(
            version: .v1, locktime: .disabled,
            ins: [.init(outpoint: .coinbase, sequence: .final, script: Script([.zero, .zero]))],
            outs: [.init(value: vector.amount, script: vector.scriptPubKey)]
        )

        // Bitcoin Core's BuildSpendingTransaction: spends the crediting output with scriptSig and witness.
        let txSpend = Transaction(
            version: .v1, locktime: .disabled,
            ins: [
                .init(
                    outpoint: txCredit.outpoint(0), sequence: .final, script: vector.scriptSig,
                    witness: Transaction.Witness(vector.witness))
            ],
            outs: [.init(value: vector.amount, script: .empty)]
        )

        if vector.expectOK {
            #expect(throws: Never.self) {
                try txSpend.verifyScripts(prevouts: [txCredit.outs[0]], config: vector.config)
            }
        } else {
            #expect(throws: Transaction.ScriptVerificationError.self) {
                try txSpend.verifyScripts(prevouts: [txCredit.outs[0]], config: vector.config)
            }
        }
    }

    // MARK: - Test vector parsing

    /// One `script_tests.json` entry, after parsing.
    private struct Vector {
        var witness: [[UInt8]]
        var amount: Amount
        var scriptSig: Script
        var scriptPubKey: Script
        var config: ScriptConfig
        var expectOK: Bool
        var comment: String
    }

    /// Bitcoin Core's test key 0, which the auto-generated taproot entries commit to.
    private static let key0 = SecretKey([UInt8](repeating: 0, count: 31) + [1])!

    private static func parseAll() -> [Vector] {
        guard
            let url = Bundle.module.url(forResource: "script_tests", withExtension: "json", subdirectory: "data"),
            let data = try? Data(contentsOf: url),
            let rawTests = try? JSONSerialization.jsonObject(with: data) as? [[Any]]
        else {
            fatalError("Missing or unparsable script_tests.json test resource.")
        }

        var vectors = [Vector]()
        for test in rawTests {
            guard !test.isEmpty else { continue }
            var position = 0
            var witness = [[UInt8]]()
            var amount = Amount(0)
            var tapscript: Script?
            var tapscriptTree: TapscriptTree?

            // The optional witness prefix: all but the last element are witness stack items, the last is the
            // amount the crediting output pays.
            if let witnessAndAmount = test[0] as? [Any] {
                guard witnessAndAmount.count >= 1 else { fatalError("Bad witness in test: \(test)") }
                for element in witnessAndAmount.dropLast() {
                    guard let element = element as? String else { fatalError("Bad witness in test: \(test)") }
                    if element.hasPrefix("#SCRIPT#") {
                        let script = try! Script(parseScript(String(element.dropFirst("#SCRIPT#".count))))
                        tapscript = script
                        witness.append(script.data)
                    } else if element == "#CONTROLBLOCK#" {
                        // The control block for the tapscript before this element, from the test key.
                        guard let tapscript else { fatalError("No script before control block: \(test)") }
                        let tree = TapscriptTree.leaf(TapscriptTree.Leaf(tapscript))
                        tapscriptTree = tree
                        guard let controlBlock = tree.controlBlock(forLeafAt: 0, internalKey: key0.xOnlyPublicKey)
                        else { fatalError("Failed to autogenerate taproot control block: \(test)") }
                        witness.append(controlBlock.serialized)
                    } else {
                        witness.append(parseHex(element))
                    }
                }
                guard let rawAmount = witnessAndAmount.last as? Double else {
                    fatalError("Bad witness amount in test: \(test)")
                }
                amount = Amount(satoshis: Int((rawAmount * 100_000_000).rounded()))
                position += 1
            }

            // Core skips rows with fewer elements than the format needs; the rest are comment-only rows.
            guard test.count >= 4 + position else { continue }

            guard let scriptSigString = test[position] as? String else { fatalError("Bad test: \(test)") }
            let scriptSig = try! Script(parseScript(scriptSigString))

            guard let scriptPubKeyString = test[position + 1] as? String else { fatalError("Bad test: \(test)") }
            let scriptPubKey: Script
            if scriptPubKeyString == "0x51 0x20 #TAPROOTOUTPUT#" {
                // Auto-generate the taproot output for the control block above.
                guard let tapscriptTree else { fatalError("No taproot script for output: \(test)") }
                scriptPubKey = .payToTaproot(internalKey: key0.xOnlyPublicKey, script: tapscriptTree)
            } else {
                scriptPubKey = try! Script(parseScript(scriptPubKeyString))
            }

            guard let flagsString = test[position + 2] as? String else { fatalError("Bad test: \(test)") }
            let config = Self.config(for: flagsString)

            guard let expected = test[position + 3] as? String else { fatalError("Bad test: \(test)") }

            let comment = (test.count > position + 4 ? test[position + 4] as? String : nil) ?? ""

            vectors.append(
                Vector(
                    witness: witness, amount: amount, scriptSig: scriptSig, scriptPubKey: scriptPubKey,
                    config: config, expectOK: expected == "OK", comment: comment))
        }
        return vectors
    }

    /// Bitcoin Core's `ParseScript`: numbers, raw `0x` bytes, quoted strings and opcode names.
    private static func parseScript(_ string: String) -> [UInt8] {
        var script = [UInt8]()
        for token in string.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).map(String.init) {
            if let number = Self.number(token) {
                script += Script([.encodeMinimally(number)]).data
            } else if token.hasPrefix("0x"), let bytes = [UInt8](hex: String(token.dropFirst(2))) {
                script += bytes
            } else if token.count >= 2, token.hasPrefix("'"), token.hasSuffix("'") {
                let inner = String(token.dropFirst().dropLast())
                script += Script([.encodeMinimally(Array(inner.utf8))]).data
            } else if let opcode = Self.opcodeByName[token] {
                script.append(opcode)
            } else {
                fatalError("Parse error: \(string)")
            }
        }
        return script
    }

    /// A whole decimal number, with an optional minus sign.
    private static func number(_ token: String) -> Int? {
        var digits = token
        let negative = digits.hasPrefix("-")
        if negative { digits.removeFirst() }
        guard !digits.isEmpty, digits.allSatisfy(\.isNumber) else { return nil }
        guard let value = Int(token) else {
            fatalError("Number out of range: \(token)")
        }
        return value
    }

    /// The opcode names Bitcoin Core's `GetOpName` defines, with and without the `OP_` prefix. The splice, bit
    /// logic and other disabled opcodes have names even though running them always fails.
    private static let opcodeByName: [String: UInt8] = {
        var names: [String: UInt8] = [:]
        func add(_ code: UInt8, _ name: String) {
            names[name] = code
            if name.hasPrefix("OP_") { names[String(name.dropFirst(3))] = code }
        }
        for code in UInt8(0x61)...UInt8(0xb9) {
            guard let operation = try! Script([code]).ops.first else { continue }
            let name = operation.keyword(.base)
            guard name != "OP_UNKNOWN" else { continue }
            add(code, name)
        }
        add(0x50, "OP_RESERVED")
        add(0x7e, "OP_CAT")
        add(0x7f, "OP_SUBSTR")
        add(0x80, "OP_LEFT")
        add(0x81, "OP_RIGHT")
        add(0x83, "OP_INVERT")
        add(0x84, "OP_AND")
        add(0x85, "OP_OR")
        add(0x86, "OP_XOR")
        add(0x8d, "OP_2MUL")
        add(0x8e, "OP_2DIV")
        add(0x95, "OP_MUL")
        add(0x96, "OP_DIV")
        add(0x97, "OP_MOD")
        add(0x98, "OP_LSHIFT")
        add(0x99, "OP_RSHIFT")
        return names
    }()

    /// The script verification flags an entry lists, with `CLEANSTACK` implying `P2SH` and `WITNESS`, as in
    /// Core's `DoTest`.
    private static func config(for flags: String) -> ScriptConfig {
        var config = ScriptConfig([])
        for flag in flags.split(separator: ",") {
            switch flag {
            case "", "NONE": break
            case "P2SH": config.insert(.payToScriptHash)
            case "STRICTENC": config.insert(.strictEncoding)
            case "DERSIG": config.insert(.strictDER)
            case "LOW_S": config.insert(.lowS)
            case "MINIMALDATA": config.insert(.minimalData)
            case "SIGPUSHONLY": config.insert(.pushOnly)
            case "NULLDUMMY": config.insert(.nullDummy)
            case "NULLFAIL": config.insert(.nullFail)
            case "CONST_SCRIPTCODE": config.insert(.constantScriptCode)
            case "MINIMALIF": config.insert(.minimalIf)
            case "CHECKLOCKTIMEVERIFY": config.insert(.checkLocktimeVerify)
            case "CHECKSEQUENCEVERIFY": config.insert(.checkSequenceVerify)
            case "WITNESS": config.insert(.witness)
            case "WITNESS_PUBKEYTYPE": config.insert(.witnessCompressedPubkey)
            case "DISCOURAGE_UPGRADABLE_NOPS": config.insert(.discourageUpgradableNoOps)
            case "DISCOURAGE_UPGRADABLE_WITNESS_PROGRAM": config.insert(.discourageUpgradableWitnessProgram)
            case "TAPROOT": config.insert(.taproot)
            case "CLEANSTACK":
                config.insert(.cleanStack)
                config.insert(.payToScriptHash)
                config.insert(.witness)
            default: fatalError("Unknown flag: \(flag)")
            }
        }
        return config
    }
}

/// Hex bytes of a witness element: empty for the empty string.
private func parseHex(_ string: String) -> [UInt8] {
    guard !string.isEmpty else { return [] }
    guard let bytes = [UInt8](hex: string) else {
        fatalError("Bad witness hex: \(string)")
    }
    return bytes
}
