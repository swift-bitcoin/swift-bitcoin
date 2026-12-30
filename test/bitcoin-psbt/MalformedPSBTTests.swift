import BitcoinBase
import BitcoinCrypto
import BitcoinPSBT
import BitcoinWallet
import Foundation
import Testing

/// Malformed PSBTs are untrusted input: parsing one throws, and never traps.
struct MalformedPSBTTests {
    /// A PSBT with one input and one output.
    static let tx = Transaction(
        version: .v2, ins: [.init(outpoint: funding.outpoint(0))],
        outs: [.init(value: 1000, script: .payToWitnessPubkeyHash(SecretKey().publicKey))])

    /// `tx`'s PSBT with `records` added to its global, input or output map.
    static func psbt(global: [UInt8] = [], input: [UInt8] = [], output: [UInt8] = []) throws -> [UInt8] {
        let base = try PartiallySignedTransaction(tx).data
        // <magic> <global map> 0x00 <input map> 0x00 <output map> 0x00
        return Array(base.dropLast(3)) + global + [0x00] + input + [0x00] + output + [0x00]
    }

    /// A key-value record with a single-byte key type.
    static func record(_ type: UInt8, _ keyData: [UInt8] = [], value: [UInt8]) -> [UInt8] {
        [UInt8(keyData.count + 1), type] + keyData + [UInt8(value.count)] + value
    }

    static let maxCompactSize: [UInt8] = [0xff] + [UInt8](repeating: 0xff, count: 8)

    @Test("Key length larger than an Int") func hugeKeyLength() throws {
        let data = try Self.psbt(input: Self.maxCompactSize + [0x00])
        #expect(throws: PartiallySignedTransactionError.self) { try PartiallySignedTransaction(data) }
    }

    @Test("Value length larger than an Int") func hugeValueLength() throws {
        let data = try Self.psbt(input: [0x01, 0x30] + Self.maxCompactSize)
        #expect(throws: PartiallySignedTransactionError.self) { try PartiallySignedTransaction(data) }
    }

    @Test("Value length past the end of the data") func valueLengthPastEnd() throws {
        let data = try Self.psbt(input: [0x01, 0x30, 0xfd, 0xff, 0x00])
        #expect(throws: PartiallySignedTransactionError.self) { try PartiallySignedTransaction(data) }
    }

    @Test("Key type larger than an Int") func hugeKeyType() throws {
        let data = try Self.psbt(input: [0x09] + Self.maxCompactSize + [0x00])
        #expect(throws: PartiallySignedTransactionError.self) { try PartiallySignedTransaction(data) }
    }

    @Test("Key type that isn't minimally encoded (BIP174)") func nonMinimalKeyType() throws {
        // Type 0x30 as `fd 30 00`.
        let data = try Self.psbt(input: [0x03, 0xfd, 0x30, 0x00, 0x00])
        #expect(throws: PartiallySignedTransactionError.self) { try PartiallySignedTransaction(data) }
    }

    @Test("Value length that isn't minimally encoded") func nonMinimalValueLength() throws {
        // An unknown input field, with its 1-byte value's length as `01` and as `fd 01 00`.
        _ = try PartiallySignedTransaction(try Self.psbt(input: [0x01, 0x30, 0x01, 0x42]))
        let data = try Self.psbt(input: [0x01, 0x30, 0xfd, 0x01, 0x00, 0x42])
        #expect(throws: PartiallySignedTransactionError.self) { try PartiallySignedTransaction(data) }
    }

    @Test("Taproot tree leaf with a script length that isn't minimally encoded") func nonMinimalTapTreeScriptLength()
        throws
    {
        // One leaf at depth 0, OP_TRUE, with its script length as `01` and as `fd 01 00`.
        _ = try PartiallySignedTransaction(try Self.psbt(output: Self.record(0x06, value: [0x00, 0xc0, 0x01, 0x51])))
        for length in [[0xfd, 0x01, 0x00], [0xfe, 0x01, 0x00, 0x00, 0x00]] as [[UInt8]] {
            let data = try Self.psbt(output: Self.record(0x06, value: [0x00, 0xc0] + length + [0x51]))
            #expect(throws: PartiallySignedTransactionError.self) { try PartiallySignedTransaction(data) }
        }
    }

    @Test("Key type longer than the key") func keyTypePastKey() throws {
        let data = try Self.psbt(input: [0x01, 0xfd, 0x30, 0x01, 0x00])
        #expect(throws: PartiallySignedTransactionError.self) { try PartiallySignedTransaction(data) }
    }

    @Test("Proprietary identifier length larger than an Int") func hugeProprietaryIdentifierLength() throws {
        let data = try Self.psbt(input: [0x0a, 0xfc] + Self.maxCompactSize + [0x00])
        #expect(throws: PartiallySignedTransactionError.self) { try PartiallySignedTransaction(data) }
    }

    @Test("Proprietary keys are <identifier length> <identifier> <subtype> <key data> (BIP174)")
    func proprietaryKeyFormat() throws {
        // Identifier "ab", subtype 5, key data 0xcc.
        let data = try Self.psbt(input: Self.record(0xfc, [0x02, 0x61, 0x62, 0x05, 0xcc], value: [0x42]))
        let psbt = try PartiallySignedTransaction(data)
        #expect(
            psbt.ins[0].proprietaryFields == [.init(identifier: [0x61, 0x62], subtype: 5, keyData: [0xcc]): [0x42]])
        #expect(psbt.data == data)
    }

    @Test("Taproot key origin with more leaf hashes than an Int") func hugeTapLeafHashCount() throws {
        let key = [UInt8](SecretKey().publicKey.xOnlyData)
        for count in [Self.maxCompactSize, [0xff, 0, 0, 0, 0, 0, 0, 0, 0x80], [0xff, 0, 0, 0, 0, 0, 0, 0, 0x40]] {
            let data = try Self.psbt(input: Self.record(0x16, key, value: count + [0, 0, 0, 0]))
            #expect(throws: PartiallySignedTransactionError.self) { try PartiallySignedTransaction(data) }
        }
    }

    @Test("Taproot tree leaf with a script length larger than an Int") func hugeTapTreeScriptLength() throws {
        for length in [Self.maxCompactSize, [0xff, 0, 0, 0, 0, 0, 0, 0, 0x80]] {
            let data = try Self.psbt(output: Self.record(0x06, value: [0x00, 0xc0] + length))
            #expect(throws: PartiallySignedTransactionError.self) { try PartiallySignedTransaction(data) }
        }
    }

    @Test(
        "Any 32-bit sighash type parses and serializes as it was (BIP174)",
        arguments: [
            [0x00, 0x00, 0x00, 0x00], [0x04, 0x00, 0x00, 0x00], [0x81, 0x00, 0x00, 0x00], [0x01, 0x02, 0x03, 0xff],
        ] as [[UInt8]])
    func anySighashType(_ value: [UInt8]) throws {
        let data = try Self.psbt(input: Self.record(0x03, value: value))
        let psbt = try PartiallySignedTransaction(data)
        #expect(psbt.ins[0].sighashType?.rawValue == value.reversed().reduce(0) { $0 << 8 | UInt32($1) })
        #expect(psbt.data == data)
    }

    @Test(
        "Taproot trees whose leaf depths make a whole tree, in depth-first order (BIP371)",
        arguments: [
            ([0], true), ([1, 1], true), ([1, 2, 2], true), ([2, 2, 1], true), ([2, 2, 2, 2], true),
            ([1, 2, 3, 3], true), ([1], false), ([2, 1], false), ([1, 1, 1], false), ([0, 0], false), ([1, 2], false),
            ([2, 2], false), ([1, 2, 2, 1], false),
        ] as [([UInt8], Bool)])
    func tapTreeShape(_ depths: [UInt8], _ isTree: Bool) throws {
        // Each leaf is OP_TRUE, with leaf version 0xc0.
        let data = try Self.psbt(output: Self.record(0x06, value: depths.flatMap { [$0, 0xc0, 0x01, 0x51] }))
        if isTree {
            let tree = try #require(try PartiallySignedTransaction(data).outs[0].tapTree)
            #expect(PartiallySignedTransaction.leavesWithDepths(tree).map(\.depth) == depths.map(Int.init))
        } else {
            #expect(throws: PartiallySignedTransactionError.self) { try PartiallySignedTransaction(data) }
        }
    }

    // MARK: Values in their format (BIP174)

    static let prevout = TransactionOutput(value: 1000, script: .payToWitnessPubkeyHash(SecretKey().publicKey))
    static let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [prevout])

    @Test(
        "A value with bytes left over",
        arguments: [
            ("PSBT_IN_NON_WITNESS_UTXO", 0x00, funding.data),
            ("PSBT_IN_WITNESS_UTXO", 0x01, prevout.data),
            ("PSBT_IN_FINAL_SCRIPTWITNESS", 0x08, Transaction.Witness([[0x01]]).data),
        ] as [(String, UInt8, [UInt8])])
    func inputValueWithExtraBytes(_ name: String, _ type: UInt8, _ value: [UInt8]) throws {
        _ = try PartiallySignedTransaction(try Self.psbt(input: Self.record(type, value: value)))
        let data = try Self.psbt(input: Self.record(type, value: value + [0x00]))
        #expect(throws: PartiallySignedTransactionError.self, "\(name)") { try PartiallySignedTransaction(data) }
    }

    @Test("An unsigned transaction with bytes left over") func unsignedTransactionWithExtraBytes() throws {
        let valid = try PartiallySignedTransaction(Self.tx).data
        // <magic> 01 00 <length> <transaction> ...
        let length = Int(valid[7])
        var data = Array(valid.prefix(7)) + [UInt8(length + 1)] + valid[8..<(8 + length)] + [0x00]
        data += valid[(8 + length)...]
        #expect(throws: PartiallySignedTransactionError.invalidValue(.global(.unsignedTransaction))) {
            try PartiallySignedTransaction(data)
        }
    }

    @Test("An extended public key with bytes left over") func extendedKeyWithExtraBytes() throws {
        let xpub = DescriptorPSBTTests.master.neutered
        let path = [UInt8](repeating: 0, count: 4)
        _ = try PartiallySignedTransaction(try Self.psbt(global: Self.record(0x01, xpub.data, value: path)))
        let data = try Self.psbt(global: Self.record(0x01, xpub.data + [0x00], value: path))
        #expect(throws: PartiallySignedTransactionError.invalidKey(.global(.extendedPublicKey))) {
            try PartiallySignedTransaction(data)
        }
    }

    @Test("A version that isn't 32 bits, or isn't known") func versionEncoding() throws {
        let fiveBytes = try Self.psbt(global: Self.record(0xfb, value: [0, 0, 0, 0, 0]))
        #expect(throws: PartiallySignedTransactionError.invalidValue(.global(.version))) {
            try PartiallySignedTransaction(fiveBytes)
        }
        for unknownVersion in [[7, 0, 0, 0], [0xff, 0xff, 0xff, 0x80]] as [[UInt8]] {
            let unknown = try Self.psbt(global: Self.record(0xfb, value: unknownVersion))
            #expect(throws: PartiallySignedTransactionError.unsupportedVersion) {
                try PartiallySignedTransaction(unknown)
            }
        }
    }

    @Test("A required time lock time past 2038 parses and round-trips (BIP370)") func post2038RequiredTimeLocktime()
        throws
    {
        let locktime = Transaction.Locktime(rawValue32: 0x8000_0000)
        let psbt = try PartiallySignedTransaction(
            ins: [.init(outpoint: .coinbase, requiredTimeLocktime: locktime)])
        let data = psbt.data
        let parsed = try PartiallySignedTransaction(data)
        #expect(parsed.ins[0].requiredTimeLocktime?.rawValue32 == 0x8000_0000)
        #expect(parsed.data == data)
    }

    @Test("An out-of-range output index throws instead of trapping") func outOfRangeOutputIndex() throws {
        let previous = Transaction(
            ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 1000, script: .payToWitnessPubkeyHash(SecretKey().publicKey))])
        let outpoint = Outpoint(tx: previous.id, out32: .max)
        let psbt = try PartiallySignedTransaction(
            ins: [.init(outpoint: outpoint, previousTransaction: previous)])
        #expect(throws: PartiallySignedTransactionError.previousTransactionMissingOutput) {
            try psbt.checkForSigning(input: 0)
        }
        #expect(throws: PartiallySignedTransactionError.previousTransactionMissingOutput) { try psbt.fee }
    }

    @Test("Bytes after the last output map") func extraDataAfterOutputMaps() throws {
        let data = try PartiallySignedTransaction(Self.tx).data + [0x00]
        #expect(throws: PartiallySignedTransactionError.extraDataAfterOutputMaps) {
            try PartiallySignedTransaction(data)
        }
    }

    // MARK: Fuzzing

    /// BIP174 (P2SH-P2WSH multisig, global xpub, finalized inputs), BIP371 (script path, tap tree) and BIP370 (every
    /// v2 field, required lock times) vectors.
    static let seeds = [
        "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",
    ]

    /// Mutations of valid PSBTs either fail to parse or go through every role without trapping.
    @Test(arguments: seeds.indices) func mutations(_ seed: Int) throws {
        let original = [UInt8](try #require(Data(base64Encoded: Self.seeds[seed])))
        var generator = SplitMix64(seed: UInt64(seed))
        for _ in 0..<2_000 {
            var data = original
            for _ in 0...Int.random(in: 0..<4, using: &generator) {
                let i = Int.random(in: 0..<data.count, using: &generator)
                switch Int.random(in: 0..<4, using: &generator) {
                case 0: data[i] = .random(in: 0...255, using: &generator)
                case 1: data[i] = [0x00, 0xfd, 0xfe, 0xff].randomElement(using: &generator)!
                case 2: data.insert(.random(in: 0...255, using: &generator), at: i)
                default: if data.count > 1 { data.remove(at: i) }
                }
            }
            guard var psbt = try? PartiallySignedTransaction(data) else { continue }
            _ = try? PartiallySignedTransaction(psbt.data)
            _ = try? psbt.checkForSigning()
            for i in psbt.ins.indices { _ = try? psbt.sign(input: i, using: SecretKey()) }
            var combined = psbt
            _ = try? combined.combine(with: psbt)
            _ = try? psbt.uniqueID
            var constructed = psbt
            if let input = psbt.ins.last { _ = try? constructed.appendInput(input) }
            if let output = psbt.outs.last { _ = try? constructed.appendOutput(output) }
            if !psbt.ins.isEmpty { _ = try? constructed.removeInput(at: 0) }
            if !psbt.outs.isEmpty { _ = try? constructed.removeOutput(at: 0) }
            var converted = psbt
            _ = try? converted.convert(to: psbt.version == .v0 ? .v2 : .v0)
            _ = try? PartiallySignedTransaction(converted.data)
            psbt.finalize()
            _ = try? psbt.extractTransaction()
        }
    }
}

/// A seeded generator, so that failures repeat.
private struct SplitMix64: RandomNumberGenerator {
    init(seed: UInt64) { state = seed }
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }
}
