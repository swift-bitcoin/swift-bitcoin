import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

struct ScriptNumberTests {
    let zeroData: [UInt8] = []
    let oneData = [UInt8]([1])
    let sixteenData = [UInt8]([16])
    let seventeenData = [UInt8]([17])
    let minusOneData = [UInt8]([0b10000001])
    let oneByteMinData = [UInt8]([0xff]) // -127
    let oneByteMaxData = [UInt8]([127])
    let twoByteMinData = [UInt8]([0xff, 0xff])
    let twoByteMaxData = [UInt8]([0xff, 0x7f])
    let threeByteMinData = [UInt8]([0xff, 0xff, 0xff])
    let threeByteMaxData = [UInt8]([0xff, 0xff, 0x7f])
    let fourByteMinData = [UInt8]([0xff, 0xff, 0xff, 0xff])
    let fourByteMaxData = [UInt8]([0xff, 0xff, 0xff, 0x7f])
    let fiveByteMinData = [UInt8]([0xff, 0xff, 0xff, 0xff, 0xff])
    let fiveByteMaxData = [UInt8]([0xff, 0xff, 0xff, 0xff, 0x7f])

    @Test("Data roundtrips")
    func dataRoundTrips() throws {
        // Zero (0)
        let zeroNum = try ScriptNumber(zeroData)
        let zeroDataBack = zeroNum.data
        #expect(zeroDataBack == zeroData)

        // One (1)
        let oneNum = try ScriptNumber(oneData)
        let oneDataBack = oneNum.data
        #expect(oneDataBack == oneData)

        // Minus one (-1)
        let minusOneNum = try ScriptNumber(minusOneData)
        let minusOneDataBack = minusOneNum.data
        #expect(minusOneDataBack == minusOneData)

        // 1-byte max (127)
        let maxNum = try ScriptNumber(oneByteMaxData)
        let maxDataBack = maxNum.data
        #expect(maxDataBack == oneByteMaxData)

        // 1-byte min (-127)
        let minNum = try ScriptNumber(oneByteMinData)
        let minDataBack = minNum.data
        #expect(minDataBack == oneByteMinData)

        // 2-byte max (0x7fff)
        let twoByteMaxNum = try ScriptNumber(twoByteMaxData)
        let twoByteMaxDataBack = twoByteMaxNum.data
        #expect(twoByteMaxDataBack == twoByteMaxData)

        // 2-byte min (0xffff)
        let twoByteMinNum = try ScriptNumber(twoByteMinData)
        let twoByteMinDataBack = twoByteMinNum.data
        #expect(twoByteMinDataBack == twoByteMinData)

        // 3-byte max (0x7fffff)
        let threeByteMaxNum = try ScriptNumber(threeByteMaxData)
        let threeByteMaxDataBack = threeByteMaxNum.data
        #expect(threeByteMaxDataBack == threeByteMaxData)

        // 3-byte min (0xffffff)
        let threeByteMinNum = try ScriptNumber(threeByteMinData)
        let threeByteMinDataBack = threeByteMinNum.data
        #expect(threeByteMinDataBack == threeByteMinData)

        // 4-byte max (0x7fffffff)
        let fourByteMaxNum = try ScriptNumber(fourByteMaxData)
        let fourByteMaxDataBack = fourByteMaxNum.data
        #expect(fourByteMaxDataBack == fourByteMaxData)

        // 4-byte min (0xffffffff)
        let fourByteMinNum = try ScriptNumber(fourByteMinData)
        let fourByteMinDataBack = fourByteMinNum.data
        #expect(fourByteMinDataBack == fourByteMinData)

        // 5-byte max (0x7fffffffff)
        let fiveByteMaxNum = try ScriptNumber(fiveByteMaxData, extendedLength: true)
        let fiveByteMaxDataBack = fiveByteMaxNum.data
        #expect(fiveByteMaxDataBack == fiveByteMaxData)

        // 5-byte min (0xffffffffff)
        let fiveByteMinNum = try ScriptNumber(fiveByteMinData, extendedLength: true)
        let fiveByteMinDataBack = fiveByteMinNum.data
        #expect(fiveByteMinDataBack == fiveByteMinData)
    }

    @Test("Encode minimally and pushed data roundtrips")
    func encodeMinimallyRoundtrips() throws {
        // Zero (0)
        var num = try ScriptNumber(zeroData)
        #expect(num.value == 0)
        var op = Script.Operation.encodeMinimally(num.value)
        #expect(op.isPush)
        var numData = num.data
        var op2 = Script.Operation.encodeMinimally(numData)
        #expect(op == op2)
        #expect(op == .zero)
        var pushedData = try #require(op.pushedData)
        #expect(pushedData == zeroData)
        #expect(pushedData == numData)

        // One (1)
        num = try ScriptNumber(oneData)
        #expect(num.value == 1)
        op = Script.Operation.encodeMinimally(num.value)
        #expect(op.isPush)
        numData = num.data
        op2 = Script.Operation.encodeMinimally(numData)
        #expect(op == op2)
        #expect(op == .constant(1))
        pushedData = try #require(op.pushedData)
        #expect(pushedData == oneData)
        #expect(pushedData == numData)

        // Minus one (-1)
        num = try ScriptNumber(minusOneData)
        #expect(num.value == -1)
        op = Script.Operation.encodeMinimally(num.value)
        #expect(op.isPush)
        numData = num.data
        op2 = Script.Operation.encodeMinimally(numData)
        #expect(op == op2)
        #expect(op == .oneNegate)
        pushedData = try #require(op.pushedData)
        #expect(pushedData == minusOneData)
        #expect(pushedData == numData)

        // Sixteen (16)
        num = try ScriptNumber(sixteenData)
        #expect(num.value == 16)
        op = Script.Operation.encodeMinimally(num.value)
        #expect(op.isPush)
        numData = num.data
        op2 = Script.Operation.encodeMinimally(numData)
        #expect(op == op2)
        #expect(op == .constant(16))
        pushedData = try #require(op.pushedData)
        #expect(pushedData == sixteenData)
        #expect(pushedData == numData)

        // Seventeen (17)
        num = try ScriptNumber(seventeenData)
        #expect(num.value == 17)
        op = Script.Operation.encodeMinimally(num.value)
        #expect(op.isPush)
        numData = num.data
        op2 = Script.Operation.encodeMinimally(numData)
        #expect(op == op2)
        #expect(op == .pushBytes(seventeenData))
        pushedData = try #require(op.pushedData)
        #expect(pushedData == seventeenData)
        #expect(pushedData == numData)
    }

    @Test("Adding")
    func adding() throws {
        var a = try ScriptNumber(zeroData)
        var a2 = a
        var b = try ScriptNumber(zeroData)
        try a.add(b)
        var dataBack = a.data
        #expect(dataBack == zeroData)
        try b.add(a2)
        dataBack = b.data
        #expect(dataBack == zeroData)

        a = try ScriptNumber(oneByteMinData)
        a2 = a
        b = try ScriptNumber(oneByteMaxData)
        try a.add(b)
        dataBack = a.data
        #expect(dataBack == zeroData)
        try b.add(a2)
        dataBack = b.data
        #expect(dataBack == zeroData)

        a = try ScriptNumber(twoByteMinData)
        a2 = a
        b = try ScriptNumber(twoByteMaxData)
        try a.add(b)
        dataBack = a.data
        #expect(dataBack == zeroData)
        try b.add(a2)
        dataBack = b.data
        #expect(dataBack == zeroData)

        a = try ScriptNumber(threeByteMinData)
        a2 = a
        b = try ScriptNumber(threeByteMaxData)
        try a.add(b)
        dataBack = a.data
        #expect(dataBack == zeroData)
        try b.add(a2)
        dataBack = b.data
        #expect(dataBack == zeroData)

        a = try ScriptNumber(fourByteMinData)
        a2 = a
        b = try ScriptNumber(fourByteMaxData)
        try a.add(b)
        dataBack = a.data
        #expect(dataBack == zeroData)
        try b.add(a2)
        dataBack = b.data
        #expect(dataBack == zeroData)

        a = try ScriptNumber(fiveByteMinData, extendedLength: true)
        a2 = a
        b = try ScriptNumber(fiveByteMaxData, extendedLength: true)
        try a.add(b)
        dataBack = a.data
        #expect(dataBack == zeroData)
        try b.add(a2)
        dataBack = b.data
        #expect(dataBack == zeroData)
    }

    @Test("Minimal Data")
    func minimalData() throws {
        var number: ScriptNumber = .negativeOne

        let zero = [UInt8]()
        number = try ScriptNumber(zero)
        #expect(number == .zero)
        number = try ScriptNumber(zero, minimal: true)
        #expect(number == .zero)

        let explicitZero = [UInt8]([0b00000000])
        number = try ScriptNumber(explicitZero)
        #expect(number == .zero)
        #expect(throws: ScriptError.zeroPaddedNumber) {
            _ = try ScriptNumber(explicitZero, minimal: true)
        }

        let zeroPaddedZero = [UInt8]([0b00000000, 0b00000000])
        number = try ScriptNumber(zeroPaddedZero)
        #expect(number == .zero)
        #expect(throws: ScriptError.zeroPaddedNumber) {
            _ = try ScriptNumber(zeroPaddedZero, minimal: true)
        }

        let doublePaddedZero = [UInt8]([0b00000000, 0b00000000, 0b00000000])
        number = try ScriptNumber(doublePaddedZero)
        #expect(number == .zero)
        #expect(throws: ScriptError.zeroPaddedNumber) {
            _ = try ScriptNumber(doublePaddedZero, minimal: true)
        }

        let negativeZero = [UInt8]([0b10000000])
        number = try ScriptNumber(negativeZero)
        #expect(number == .zero)
        #expect(throws: ScriptError.negativeZero) {
            _ = try ScriptNumber(negativeZero, minimal: true)
        }

        let negativeZeroPadded = [UInt8]([0b00000000, 0b10000000]) // Little endian
        number = try ScriptNumber(negativeZeroPadded)
        #expect(number == .zero)
        #expect(throws: ScriptError.negativeZero) {
            _ = try ScriptNumber(negativeZeroPadded, minimal: true)
        }

        let negativeZeroDoublePadded = [UInt8]([0b00000000, 0b00000000, 0b10000000])
        number = try ScriptNumber(negativeZeroDoublePadded)
        #expect(number == .zero)
        #expect(throws: ScriptError.negativeZero) {
            _ = try ScriptNumber(negativeZeroDoublePadded, minimal: true)
        }

        let negativeOne = [UInt8]([0b10000001])
        number = try ScriptNumber(negativeOne)
        #expect(number == .negativeOne)
        number = try ScriptNumber(negativeOne, minimal: true)
        #expect(number == .negativeOne)

        let negativeOnePadded = [UInt8]([0b00000001, 0b10000000])
        number = try ScriptNumber(negativeOnePadded)
        #expect(number == .negativeOne)
        #expect(throws: ScriptError.zeroPaddedNumber) {
            _ = try ScriptNumber(negativeOnePadded, minimal: true)
        }

        let negativeOneDoublePadded = [UInt8]([0b00000001, 0b00000000, 0b10000000])
        number = try ScriptNumber(negativeOneDoublePadded)
        #expect(number == .negativeOne)
        #expect(throws: ScriptError.zeroPaddedNumber) {
            _ = try ScriptNumber(negativeOneDoublePadded, minimal: true)
        }

        let minus127 = [UInt8]([0b11111111])
        number = try ScriptNumber(minus127)
        #expect(number.value == -127)
        number = try ScriptNumber(minus127, minimal: true)
        #expect(number.value == -127)

        let possitive255 = [UInt8]([0b11111111, 0b00000000])
        number = try ScriptNumber(possitive255)
        #expect(number.value == 255)
        number = try ScriptNumber(possitive255, minimal: true)
        #expect(number.value == 255)

        let possitive255Padded = [UInt8]([0b11111111, 0b00000000, 0b00000000])
        number = try ScriptNumber(possitive255Padded)
        #expect(number.value == 255)
        #expect(throws: ScriptError.zeroPaddedNumber) {
            _ = try ScriptNumber(possitive255Padded, minimal: true)
        }

        let maxBytesPadded = [UInt8]([0b00000000, 0b00000000, 0b00000000, 0b01000000, 0b00000000])
        number = try ScriptNumber(maxBytesPadded, extendedLength: true)
        #expect(number.value == 0x4000_0000)
        #expect(throws: ScriptError.zeroPaddedNumber) {
            _ = try ScriptNumber(maxBytesPadded, extendedLength: true, minimal: true)
        }

        let maxBytesPaddingOk = [UInt8]([0b00000000, 0b00000000, 0b00000000, 0b10000000, 0b00000000])
        number = try ScriptNumber(maxBytesPaddingOk, extendedLength: true)
        #expect(number.value == 0x8000_0000)
        number = try ScriptNumber(maxBytesPaddingOk, extendedLength: true, minimal: true)
        #expect(number.value == 0x8000_0000)
    }
}
