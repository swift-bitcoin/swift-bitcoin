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
        let psbt = try PartiallySignedTransaction(
            tx,
            ins: [
                .init(outpoint: fund0.outpoint(0), previousTransaction: fund0),
                .init(outpoint: fund1.outpoint(1), previousTransaction: fund1),
            ],
            outs: [
                .init(value: 1, script: .empty), .init(value: 2, script: .empty), .init(value: 4, script: .empty),
            ])
        let psbtData = psbt.data
        let psbt2 = try PartiallySignedTransaction(psbtData)
        #expect(psbt == psbt2)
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
        let psbt = try PartiallySignedTransaction(
            tx, proprietaryInfo: proprietaryInfo,
            ins: [
                .init(outpoint: fund0.outpoint(0), previousTransaction: fund0, proprietaryInfo: proprietaryInfo),
                .init(outpoint: fund1.outpoint(1), previousTransaction: fund1, proprietaryInfo: proprietaryInfo),
            ],
            outs: [
                .init(value: 1, script: .empty, proprietaryInfo: proprietaryInfo),
                .init(value: 2, script: .empty, proprietaryInfo: proprietaryInfo),
                .init(value: 4, script: .empty, proprietaryInfo: proprietaryInfo),
            ])
        let psbtData = psbt.data
        let psbt2 = try PartiallySignedTransaction(psbtData)
        #expect(psbt == psbt2)
    }
}
