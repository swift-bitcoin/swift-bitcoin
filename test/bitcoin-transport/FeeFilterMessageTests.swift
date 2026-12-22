import BitcoinBase
import BitcoinCrypto
import Testing

@testable import BitcoinTransport

struct FeeFilterMessageTests {
    @Test(
        "A fee rate is a signed 64-bit amount, as in Bitcoin Core, and any value parses",
        arguments: [
            [0xe8, 0x03, 0, 0, 0, 0, 0, 0], // 1,000
            [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], // -1; used to be read as UInt64.max, which trapped
            [0, 0, 0, 0, 0, 0, 0, 0x80], // Int64.min
        ] as [[UInt8]])
    func anyValue(payload: [UInt8]) throws {
        let message = try FeeFilterMessage(payload)
        #expect(message.data == payload)
    }

    @Test func value() throws {
        #expect(
            try FeeFilterMessage([0xe8, 0x03, 0, 0, 0, 0, 0, 0]).feeRate == FeeRate(satoshisPerKilovirtualByte: 1_000))
        #expect(
            try FeeFilterMessage([UInt8](repeating: 0xff, count: 8)).feeRate == FeeRate(satoshisPerKilovirtualByte: -1))
    }
}
