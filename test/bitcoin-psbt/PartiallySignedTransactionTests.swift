import BitcoinBase
import BitcoinCrypto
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
            _ = try PartiallySignedTransaction(Array(psbt.data.dropFirst()))
            Issue.record("A PSBT without its magic bytes was parsed.")
        } catch .invalidPrefix {
        } catch {
            Issue.record("Unexpected error \(error).")
        }
    }

    @Test func proprietary() throws {
        let proprietaryInfo = [
            Array("satoshi".utf8): [
                ProprietaryKey(type: 0, data: .init([0])): [UInt8]([0, 0, 0]),
                ProprietaryKey(type: .max, data: .init([1, 2, 3])): [UInt8]([1, 2, 3, 4, 5, 6]),
            ],
            Array("hal".utf8): [
                ProprietaryKey(type: 101, data: .init([0, 0, 0])): [UInt8]([1, 0, 1]),
                ProprietaryKey(type: 1, data: .init([1, 1, 1, 1])): [UInt8]([2, 3, 4, 5, 6]),
            ],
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
        psbt.proprietaryInfo = proprietaryInfo
        for i in psbt.ins.indices {
            psbt[input: i].previousTransaction = [fund0, fund1][i]
            psbt[input: i].proprietaryInfo = proprietaryInfo
        }
        for i in psbt.outs.indices { psbt[output: i].proprietaryInfo = proprietaryInfo }
        let psbtData = psbt.data
        let psbt2 = try PartiallySignedTransaction(psbtData)
        #expect(psbt == psbt2)
    }
}
