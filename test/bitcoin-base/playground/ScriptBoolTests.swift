import Foundation
import Testing

@testable import BitcoinBase

struct ScriptBoolTests {
    let zeroData: [UInt8] = []
    let oneData = [UInt8]([1])

    @Test("Boolean false")
    func booleanFalse() {
        let negativeZero = [UInt8]([0x80])
        let falseValue = [UInt8]([0])
        let falseValue1 = [UInt8]([0, 0])
        let falseValue2 = [UInt8]([0, 0x80])
        let falseValue3 = [UInt8]([0, 0, 0x80])

        var b = ScriptBool(zeroData)
        #expect(!b.value)
        b = ScriptBool(negativeZero)
        #expect(!b.value)
        b = ScriptBool(falseValue)
        #expect(!b.value)
        b = ScriptBool(falseValue1)
        #expect(!b.value)
        b = ScriptBool(falseValue2)
        #expect(!b.value)
        b = ScriptBool(falseValue3)
        #expect(!b.value)
    }

    @Test("Boolean true")
    func booleanTrue() {
        let trueValue = [UInt8]([1])
        let trueValue1 = [UInt8]([0, 1])
        let trueValue2 = [UInt8]([1, 0])
        let trueValue3 = [UInt8]([0x80, 0])

        var b = ScriptBool(oneData)
        #expect(b.value)
        b = ScriptBool(trueValue)
        #expect(b.value)
        b = ScriptBool(trueValue1)
        #expect(b.value)
        b = ScriptBool(trueValue2)
        #expect(b.value)
        b = ScriptBool(trueValue3)
        #expect(b.value)
    }
}
