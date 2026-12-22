import BitcoinBase
import Testing

/// `FeeRate.fee(forVirtualSize:)` against Bitcoin Core's `CFeeRate::GetFee`: rate * size / 1,000, rounded up, and
/// at least one satoshi below zero for a negative rate.
struct FeeRateTests {
    static func fee(_ rate: Amount, _ size: Int) -> Amount {
        FeeRate(satoshisPerKilovirtualByte: rate).fee(forVirtualSize: size)
    }

    @Test func zeroRate() {
        for size in [0, 1, 1_000, 100_000] {
            #expect(Self.fee(0, size) == 0)
        }
    }

    @Test func wholeSatoshisPerVirtualByte() {
        for size in [0, 1, 121, 999, 1_000, 9_000] {
            #expect(Self.fee(1_000, size) == Amount(satoshis: size))
            #expect(Self.fee(-1_000, size) == Amount(satoshis: -size))
        }
    }

    @Test("Fees round up")
    func roundsUp() {
        #expect(Self.fee(123, 0) == 0)
        #expect(Self.fee(123, 8) == 1) // 0.984
        #expect(Self.fee(123, 9) == 2) // 1.107
        #expect(Self.fee(123, 121) == 15) // 14.883
        #expect(Self.fee(123, 999) == 123) // 122.877
        #expect(Self.fee(123, 1_000) == 123)
        #expect(Self.fee(123, 9_000) == 1_107)
    }

    @Test("A negative rate rounds up too, but a non-empty size costs at least one satoshi below zero")
    func negativeRate() {
        #expect(Self.fee(-123, 0) == 0)
        #expect(Self.fee(-123, 8) == -1) // -0.984 rounds up to 0
        #expect(Self.fee(-123, 9) == -1) // -1.107
        #expect(Self.fee(-123, 121) == -14) // -14.883
        #expect(Self.fee(-123, 9_000) == -1_107)
    }

    @Test("A fee too large for 64 bits is clamped, not trapped")
    func clamped() {
        let huge = Amount.maxMoney + Amount.maxMoney + Amount.maxMoney + Amount.maxMoney
        #expect(Self.fee(huge, 1_000_000_000) > huge)
        let max = FeeRate(satoshisPerKilovirtualByte: Amount(satoshis: .max))
        #expect(max.fee(forVirtualSize: 2_000) == Amount(satoshis: .max))
        let min = FeeRate(satoshisPerKilovirtualByte: Amount(satoshis: .min))
        #expect(min.fee(forVirtualSize: 2_000) == Amount(satoshis: .min))
    }

    @Test func perVirtualByte() {
        let rate = FeeRate(satoshisPerVirtualByte: 2)
        #expect(rate.satoshisPerKilovirtualByte == 2_000)
        #expect(rate.fee(forVirtualSize: 141) == 282)
        #expect(rate > FeeRate(satoshisPerKilovirtualByte: 1_999))
        #expect(rate.description == "2000 sat/kvB")
    }
}
