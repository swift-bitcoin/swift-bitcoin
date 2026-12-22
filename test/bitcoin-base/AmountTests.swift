import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

struct AmountTests {
    @Test("Money range is 0 to 21 million bitcoin, inclusive (Bitcoin Core's MoneyRange)")
    func moneyRange() {
        #expect(Amount.maxMoney == Amount(satoshis: 21_000_000 * Amount.satoshisPerBitcoin))
        #expect(Amount.zero.isInMoneyRange)
        #expect(Amount.maxMoney.isInMoneyRange)
        #expect(!Amount(satoshis: -1).isInMoneyRange)
        #expect(!(Amount.maxMoney + 1).isInMoneyRange)
    }

    @Test("Amounts out of money range can be represented, for validation to reject")
    func outOfRange() throws {
        // A transaction output parses whatever its value is.
        for value in [Amount(satoshis: -1), .maxMoney + 1, -.maxMoney] {
            let output = TransactionOutput(value: value)
            #expect(try TransactionOutput(output.data).value == value)
        }
    }

    @Test func arithmetic() {
        let a: Amount = 50_000
        #expect(a + 1_000 == 51_000)
        #expect(a - 51_000 == -1_000)
        #expect(-a == Amount(satoshis: -50_000))
        #expect(a.satoshis == 50_000)
        #expect(a > 49_999)
        #expect([a, 1, 2].reduce(.zero, +) == 50_003)
    }

    @Test("Encodes as a number of satoshis")
    func codable() throws {
        let data = try JSONEncoder().encode([Amount.maxMoney])
        #expect(String(decoding: data, as: UTF8.self) == "[2100000000000000]")
        #expect(try JSONDecoder().decode([Amount].self, from: data) == [.maxMoney])
        #expect(Amount.maxMoney.description == "2100000000000000")
    }
}
