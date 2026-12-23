import BitcoinBase
import BitcoinCrypto
import BitcoinMiniscript
import BitcoinPSBT
import Foundation
import Testing

struct PartiallySignedTransactionTests {
    @Test func basicRoundtrip() throws {
        let fund0 = Transaction(ins: [.init(outpoint: .coinbase)], outs: [.init(value: 3)])
        let fund1 = Transaction(ins: [.init(outpoint: .coinbase)], outs: [.init(value: 2), .init(value: 5)])
        let tx = Transaction(
            ins: [
                .init(outpoint: fund0.outpoint(0)),
                .init(outpoint: fund1.outpoint(1)),
            ],
            outs: [
                .init(value: 1),
                .init(value: 2),
                .init(value: 4),
            ])
        var psbt = try PartiallySignedTransaction(tx)
        psbt[input: 0].previousTransaction = fund0
        psbt[input: 1].previousTransaction = fund1
        let psbtData = psbt.data
        let psbt2 = try PartiallySignedTransaction(psbtData)
        #expect(psbt == psbt2)
    }

    @Test("PSBTs round-trip through base64, the text form of BIP174, with typed errors")
    func base64() throws {
        let tx = Transaction(ins: [.init(outpoint: .coinbase)], outs: [.init(value: 1)])
        let psbt = try PartiallySignedTransaction(tx)
        #expect(psbt.base64 == Base64.encode(psbt.data))
        #expect(try PartiallySignedTransaction(base64: psbt.base64) == psbt)
        #expect(throws: PartiallySignedTransactionError.invalidBase64) {
            try PartiallySignedTransaction(base64: "not base64!")
        }
        // The errors are typed, so they can be matched without a cast.
        do {
            _ = try PartiallySignedTransaction(psbt.serialized.dropFirst())
            Issue.record("A PSBT without its magic bytes was parsed.")
        } catch .invalidPrefix {
        } catch {
            Issue.record("Unexpected error \(error).")
        }
    }

    @Test("Sighash types are the field's value: SIGHASH_DEFAULT, a sighash type, or another value")
    func sighashTypes() {
        typealias InputSighashType = PartiallySignedTransaction.Input.SighashType
        #expect(InputSighashType(rawValue: 0) == .default)
        #expect(InputSighashType(rawValue: 0x83) == .sighash(.singleAnyCanPay))
        #expect(InputSighashType(rawValue: 0x101) == .unknown(0x101))
        guard case .sighash(.allAnyCanPay) = InputSighashType(rawValue: 0x81) else {
            Issue.record("0x81 isn't SIGHASH_ALL|SIGHASH_ANYONECANPAY.")
            return
        }
        // Equal by value, however they're made.
        #expect(InputSighashType.unknown(1) == .sighash(.all))
        #expect(Set([InputSighashType.unknown(2), .sighash(.none)]).count == 1)
        #expect(InputSighashType.sighash(.none).rawValue == 2)
    }

    @Test("Errors describe themselves in a phrase, and fields by their BIP names")
    func errorDescriptions() {
        #expect(
            PartiallySignedTransactionError.invalidValue(.input(.redeemScript)).description
                == "invalid value of PSBT_IN_REDEEM_SCRIPT")
        #expect(
            "\(PartiallySignedTransactionError.invalidKey(.global(.extendedPublicKey)))"
                == "invalid key data of PSBT_GLOBAL_XPUB")
        #expect(
            PartiallySignedTransactionError.combiningConflictingValues(.output(.tapTree)).description
                == "the PSBTs have different values of PSBT_OUT_TAP_TREE")
        #expect(PartiallySignedTransactionError.unfinalizedInput(2).description == "input 2 isn't finalized")
        #expect(
            FinalizationError.satisfaction(.unavailable).description
                == "the input lacks signatures, preimages or timelocks its script needs")
        // Every key type has its own name.
        let names =
            PartiallySignedTransaction.KeyType.allCases.map(\.description)
            + PartiallySignedTransaction.Input.KeyType.allCases.map(\.description)
            + PartiallySignedTransaction.Output.KeyType.allCases.map(\.description)
        #expect(Set(names).count == names.count)
        #expect(names.allSatisfy { $0.hasPrefix("PSBT_") })
    }

    @Test("The fee is what the inputs spend minus what the outputs pay, with the amounts the PSBT proves")
    func fee() throws {
        let script = Script.payToWitnessPubkeyHash(SecretKey().publicKey)
        let funding = Transaction(
            ins: [.init(outpoint: .coinbase)], outs: [.init(value: 60_000, script: script), .init(value: 40_000)])
        let tx = Transaction(
            version: .v2, ins: [.init(outpoint: funding.outpoint(0)), .init(outpoint: funding.outpoint(1))],
            outs: [.init(value: 99_000, script: script)])
        var psbt = try PartiallySignedTransaction(tx)
        #expect(throws: PartiallySignedTransactionError.missingPreviousOutput) { try psbt.fee }
        psbt[input: 0].witnessPreviousOutput = funding.outs[0]
        psbt[input: 1].witnessPreviousOutput = funding.outs[1]
        #expect(try psbt.fee == 1_000)

        // A previous transaction proves its output's amount, so it wins over a witness previous output.
        psbt[input: 1].witnessPreviousOutput = .init(value: 140_000)
        #expect(try psbt.fee == 101_000)
        psbt[input: 1].previousTransaction = funding
        #expect(try psbt.fee == 1_000)
        psbt[input: 1].previousTransaction = Transaction(
            ins: [.init(outpoint: .coinbase)], outs: funding.outs.reversed())
        #expect(throws: PartiallySignedTransactionError.transactionIDMismatch) { try psbt.fee }
        psbt[input: 1].previousTransaction = nil

        // Amounts, and what they add up to, from 0 to 21 million bitcoin.
        let maxMoney = Amount.maxMoney
        let huge = Amount(rawValue: .max)
        for (amount0, amount1) in [(-1, 0), (maxMoney + 1, 0), (maxMoney, 1), (huge, huge)] as [(Amount, Amount)] {
            psbt[input: 0].witnessPreviousOutput = .init(value: amount0)
            psbt[input: 1].witnessPreviousOutput = .init(value: amount1)
            #expect(throws: PartiallySignedTransactionError.amountOutOfRange) { try psbt.fee }
        }
        psbt[input: 0].witnessPreviousOutput = .init(value: maxMoney)
        psbt[input: 1].witnessPreviousOutput = .init(value: 0)
        #expect(try psbt.fee == maxMoney - 99_000)
    }

    @Test("A PSBT is finalized when each input is, and its description is its base64")
    func finalizedAndDescription() throws {
        let secretKey = SecretKey()
        let script = Script.payToWitnessPubkeyHash(secretKey.publicKey)
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [.init(value: 10_000, script: script)])
        let tx = Transaction(
            version: .v2, ins: [.init(outpoint: funding.outpoint(0))], outs: [.init(value: 9_000, script: script)])
        var psbt = try PartiallySignedTransaction(tx)
        psbt[input: 0].witnessPreviousOutput = funding.outs[0]
        #expect(psbt.description == psbt.base64 && "\(psbt)" == psbt.base64)
        try psbt.sign(input: 0, using: secretKey)
        #expect(!psbt.isFinalized && !psbt.ins[0].isFinalized)
        #expect(psbt.finalize().isEmpty)
        #expect(psbt.isFinalized && psbt.ins[0].isFinalized)
    }

    @Test func proprietary() throws {
        typealias Key = PartiallySignedTransaction.ProprietaryKey
        let (satoshi, hal) = (Array("satoshi".utf8), Array("hal".utf8))
        let proprietaryFields: [Key: [UInt8]] = [
            Key(identifier: satoshi, subtype: 0, keyData: [0]): [0, 0, 0],
            Key(identifier: satoshi, subtype: .max, keyData: [1, 2, 3]): [1, 2, 3, 4, 5, 6],
            Key(identifier: hal, subtype: 101, keyData: [0, 0, 0]): [1, 0, 1],
            Key(identifier: hal, subtype: 1, keyData: [1, 1, 1, 1]): [2, 3, 4, 5, 6],
            Key(identifier: [], subtype: 7): [8],
        ]
        let fund0 = Transaction(ins: [.init(outpoint: .coinbase)], outs: [.init(value: 3)])
        let fund1 = Transaction(ins: [.init(outpoint: .coinbase)], outs: [.init(value: 2), .init(value: 5)])
        let tx = Transaction(
            ins: [
                .init(outpoint: fund0.outpoint(0)),
                .init(outpoint: fund1.outpoint(1)),
            ],
            outs: [
                .init(value: 1),
                .init(value: 2),
                .init(value: 4),
            ])
        var psbt = try PartiallySignedTransaction(tx)
        psbt.proprietaryFields = proprietaryFields
        for i in psbt.ins.indices {
            psbt[input: i].previousTransaction = [fund0, fund1][i]
            psbt[input: i].proprietaryFields = proprietaryFields
        }
        for i in psbt.outs.indices { psbt[output: i].proprietaryFields = proprietaryFields }
        let psbtData = psbt.data
        let psbt2 = try PartiallySignedTransaction(psbtData)
        #expect(psbt == psbt2)

        // The combiner merges the fields of one identifier, as any others.
        var other = try PartiallySignedTransaction(tx)
        let more = Key(identifier: satoshi, subtype: 2)
        other.proprietaryFields = [more: [9]]
        other[input: 0].proprietaryFields = [more: [9]]
        other[output: 0].proprietaryFields = [more: [9]]
        try psbt.combine(with: other)
        #expect(psbt.proprietaryFields == proprietaryFields.merging([more: [9]]) { $1 })
        #expect(psbt.ins[0].proprietaryFields[more] == [9] && psbt.outs[0].proprietaryFields[more] == [9])
    }
}
