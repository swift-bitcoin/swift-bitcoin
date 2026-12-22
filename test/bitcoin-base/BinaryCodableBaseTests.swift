import BinaryParsing
import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

struct BinaryCodableBaseTests {
    @Test func outpointRoundtrip() throws {
        let o = Outpoint.coinbase
        var counter = BinarySizeCounter()
        counter.count(o)
        let data = try [UInt8](capacity: counter.size) { out in
            try o.encode(into: &out)
        }
        let o2 = try Outpoint(data)
        #expect(o == o2)
    }

    @Test func scriptOpRoundtrip() throws {
        let basicOp = Script.Operation.checkSig
        var counter = BinarySizeCounter()
        counter.count(basicOp)
        var data = try [UInt8](capacity: counter.size) { out in
            try basicOp.encode(into: &out)
        }

        let basicOp2 = try Script.Operation(data)
        #expect(basicOp == basicOp2)

        let minPush = Script.Operation.pushBytes(.init([0, 1, 2]))
        counter = BinarySizeCounter()
        counter.count(minPush)
        data = try [UInt8](capacity: counter.size) { out in
            try minPush.encode(into: &out)
        }

        let minPush2 = try Script.Operation(data)
        #expect(minPush == minPush2)
    }

    @Test func scriptRoundtrip() throws {
        let emptyScript = Script.empty
        var counter = BinarySizeCounter()
        counter.count(emptyScript)
        var data = try [UInt8](capacity: counter.size) { out in
            try emptyScript.encode(into: &out)
        }

        let emptyScript2 = try Script(data)
        #expect(emptyScript == emptyScript2)

        let minPush: Script = [Script.Operation.pushBytes(.init([0, 1, 2]))]
        counter = BinarySizeCounter()
        counter.count(minPush)
        data = try [UInt8](capacity: counter.size) { out in
            try minPush.encode(into: &out)
        }

        let minPush2 = try Script(data)
        #expect(minPush == minPush2)
    }

    @Test func scriptPrefixedRoundtrip() throws {
        let emptyScript = Script.empty
        var counter = BinarySizeCounter()
        emptyScript.countBytes(into: &counter, format: .prefixed)
        var data = try [UInt8](capacity: counter.size) { out in
            try emptyScript.encode(into: &out, format: .prefixed)
        }

        let emptyScript2 = try Script(data, binaryFormat: .prefixed)
        #expect(emptyScript == emptyScript2)

        let minPush: Script = [Script.Operation.pushBytes(.init([0, 1, 2]))]
        counter = BinarySizeCounter()
        minPush.countBytes(into: &counter, format: .prefixed)
        data = try [UInt8](capacity: counter.size) { out in
            try minPush.encode(into: &out, format: .prefixed)
        }

        let minPush2 = try Script(data, binaryFormat: .prefixed)
        #expect(minPush == minPush2)
    }

    @Test func sequenceRoundtrip() throws {
        let final = Transaction.Input.Sequence.final
        var counter = BinarySizeCounter()
        counter.count(final)
        var data = try [UInt8](capacity: counter.size) { out in
            try final.encode(into: &out)
        }

        let final2 = try Transaction.Input.Sequence(data)
        #expect(final == final2)

        let maxBlocks = Transaction.Input.Sequence.maxLocktimeBlocks
        counter = BinarySizeCounter()
        counter.count(maxBlocks)
        data = try [UInt8](capacity: counter.size) { out in
            try maxBlocks.encode(into: &out)
        }

        let maxBlocks2 = try Transaction.Input.Sequence(data)
        #expect(maxBlocks == maxBlocks2)
    }

    @Test func combinedRoundtrip() throws {
        let outpoint = Outpoint.coinbase
        let emptyScript = Script.empty
        let sequence = Transaction.Input.Sequence.final
        var counter = BinarySizeCounter()
        counter.count(outpoint)
        emptyScript.countBytes(into: &counter, format: .prefixed)
        counter.count(sequence)
        let data = try [UInt8](capacity: counter.size) { out in
            try outpoint.encode(into: &out)
            try emptyScript.encode(into: &out, format: .prefixed)
            try sequence.encode(into: &out)
        }

        let (outpoint2, emptyScript2, sequence2) = try data.withParserSpan { input in
            (
                try Outpoint(parsing: &input),
                try Script(parsing: &input, format: .prefixed),
                try Transaction.Input.Sequence(parsing: &input)
            )
        }
        #expect(outpoint == outpoint2)
        #expect(emptyScript == emptyScript2)
        #expect(sequence == sequence2)
    }

    @Test func inputRoundtrip() throws {
        let i = Transaction.Input(outpoint: .coinbase)
        var counter = BinarySizeCounter()
        counter.count(i)
        let data = try [UInt8](capacity: counter.size) { out in
            try i.encode(into: &out)
        }

        let i2 = try Transaction.Input(data)
        #expect(i == i2)
    }

    @Test(
        "Outs",
        arguments: [
            (
                420_000_000,
                [
                    0x51, 0x20, 0x53, 0xa1, 0xf6, 0xe4, 0x54, 0xdf, 0x1a, 0xa2, 0x77, 0x6a, 0x28, 0x14, 0xa7, 0x21,
                    0x37, 0x2d, 0x62, 0x58, 0x05, 0x0d, 0xe3, 0x30, 0xb3, 0xc6, 0xd1, 0x0e, 0xe8, 0xf4, 0xe0, 0xdd,
                    0xa3, 0x43,
                ]
            ),
            (
                462_000_000,
                [
                    0x51, 0x20, 0x14, 0x7c, 0x9c, 0x57, 0x13, 0x2f, 0x6e, 0x7e, 0xcd, 0xdb, 0xa9, 0x80, 0x0b, 0xb0,
                    0xc4, 0x44, 0x92, 0x51, 0xc9, 0x2a, 0x1e, 0x60, 0x37, 0x1e, 0xe7, 0x75, 0x57, 0xb6, 0x62, 0x0f,
                    0x3e, 0xa3,
                ]
            ),
            (
                294_000_000,
                [
                    0x76, 0xa9, 0x14, 0x75, 0x1e, 0x76, 0xe8, 0x19, 0x91, 0x96, 0xd4, 0x54, 0x94, 0x1c, 0x45, 0xd1,
                    0xb3, 0xa3, 0x23, 0xf1, 0x43, 0x3b, 0xd6, 0x88, 0xac,
                ]
            ),
            (
                504_000_000,
                [
                    0x51, 0x20, 0xe4, 0xd8, 0x10, 0xfd, 0x50, 0x58, 0x62, 0x74, 0xfa, 0xce, 0x62, 0xb8, 0xa8, 0x07,
                    0xeb, 0x97, 0x19, 0xce, 0xf4, 0x9c, 0x04, 0x17, 0x7c, 0xc6, 0xb7, 0x6a, 0x9a, 0x42, 0x51, 0xd5,
                    0x45, 0x0e,
                ]
            ),
            (
                630_000_000,
                [
                    0x51, 0x20, 0x91, 0xb6, 0x4d, 0x53, 0x24, 0x72, 0x3a, 0x98, 0x51, 0x70, 0xe4, 0xdc, 0x5a, 0x0f,
                    0x84, 0xc0, 0x41, 0x80, 0x4f, 0x2c, 0xd1, 0x26, 0x60, 0xfa, 0x5d, 0xec, 0x09, 0xfc, 0x21, 0x78,
                    0x36, 0x05,
                ]
            ),
            (
                378_000_000,
                [
                    0x00, 0x14, 0x7d, 0xd6, 0x55, 0x92, 0xd0, 0xab, 0x2f, 0xe0, 0xd0, 0x25, 0x7d, 0x57, 0x1a, 0xbf,
                    0x03, 0x2c, 0xd9, 0xdb, 0x93, 0xdc,
                ]
            ),
            (
                672_000_000,
                [
                    0x51, 0x20, 0x75, 0x16, 0x9f, 0x40, 0x01, 0xaa, 0x68, 0xf1, 0x5b, 0xbe, 0xd2, 0x8b, 0x21, 0x8d,
                    0xf1, 0xd0, 0xa6, 0x2c, 0xbb, 0xcf, 0x11, 0x88, 0xc6, 0x66, 0x51, 0x10, 0xc2, 0x93, 0xc9, 0x07,
                    0xb8, 0x31,
                ]
            ),
            (
                546_000_000,
                [
                    0x51, 0x20, 0x71, 0x24, 0x47, 0x20, 0x6d, 0x7a, 0x52, 0x38, 0xac, 0xc7, 0xff, 0x53, 0xfb, 0xe9,
                    0x4a, 0x3b, 0x64, 0x53, 0x9a, 0xd2, 0x91, 0xc7, 0xcd, 0xbc, 0x49, 0x0b, 0x75, 0x77, 0xe4, 0xb1,
                    0x7d, 0xf5,
                ]
            ),
            (
                588_000_000,
                [
                    0x51, 0x20, 0x77, 0xe3, 0x0a, 0x55, 0x22, 0xdd, 0x9f, 0x89, 0x4c, 0x3f, 0x8b, 0x8b, 0xd4, 0xc4,
                    0xb2, 0xcf, 0x82, 0xca, 0x7d, 0xa8, 0xa3, 0xea, 0x6a, 0x23, 0x96, 0x55, 0xc3, 0x9c, 0x05, 0x0a,
                    0xb2, 0x20,
                ]
            ),
        ] as [(Amount, [UInt8])])
    func outputRoundtrip(value: Amount, script: [UInt8]) throws {
        let txOut = TransactionOutput(value: value, script: try .init(script))
        var counter = BinarySizeCounter()
        counter.count(txOut)
        let data = try [UInt8](capacity: counter.size) { out in
            try txOut.encode(into: &out)
        }

        let txOut2 = try TransactionOutput(data)
        #expect(txOut == txOut2)
    }

    @Test func unparsableScript() throws {
        let scriptData = [UInt8]([
            0xac, 0x9a, 0x87, 0xf5, 0x59, 0x4b, 0xe2, 0x08, 0xf8, 0x53, 0x2d, 0xb3, 0x8c, 0xff, 0x67, 0x0c, 0x45, 0x0e,
            0xd2, 0xfe, 0xa8, 0xfc, 0xde, 0xfc, 0xc9, 0xa6, 0x63, 0xf7, 0x8b, 0xab, 0x96, 0x2b,
        ])
        let script = try Script(scriptData)

        // Swift Binary Parsing
        let script3 = try scriptData.withParserSpan { input in
            try Script(parsing: &input)
        }
        #expect(script3.unparsable == script.unparsable)
        #expect(script3 == script)

        var counter = BinarySizeCounter()
        counter.count(script)

        var data = try [UInt8](capacity: counter.size) { out in
            try script.encode(into: &out)
        }

        #expect(data == scriptData)

        // Swift Binary Parsing
        let scriptData3 = try withTemporaryAllocation(byteCount: counter.size, alignment: 1) { span in
            try script3.encode(into: &span)
            return [UInt8](span.bytes)
        }
        #expect(scriptData3 == scriptData)

        let prefixedData = [UInt8]([0x20]) + scriptData
        let script2 = try Script(prefixedData, binaryFormat: .prefixed)
        #expect(script2.unparsable == script.unparsable)
        #expect(script2 == script)

        // Swift Binary Parsing
        let script4 = try prefixedData.withParserSpan { input in
            try Script(parsing: &input, format: .prefixed)
        }
        #expect(script4.unparsable == script.unparsable)
        #expect(script4 == script)

        counter = BinarySizeCounter()
        script2.countBytes(into: &counter, format: .prefixed)

        data = try [UInt8](capacity: counter.size) { out in
            try script2.encode(into: &out, format: .prefixed)
        }

        #expect(prefixedData == data)

        // Swift Binary Parsing
        let scriptData4 = try withTemporaryAllocation(byteCount: counter.size, alignment: 1) { span in
            try script4.encode(into: &span, format: .prefixed)
            return [UInt8](span.bytes)
        }
        #expect(scriptData4 == prefixedData)
    }

    @Test func txRoundtrip() throws {
        let tx = Transaction(
            ins: [
                .init(outpoint: .coinbase, witness: .init([.init()])),
                .init(outpoint: .coinbase),
                .init(outpoint: .coinbase, witness: .init([.init()])),
            ], outs: [])
        let data = tx.data
        let tx2 = try Transaction(data)
        #expect(tx == tx2)
    }
}
