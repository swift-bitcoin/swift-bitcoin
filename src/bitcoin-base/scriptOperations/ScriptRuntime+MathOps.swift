import BitcoinCrypto
import Foundation

extension ScriptRuntime {
    /// The number -1 is pushed onto the stack.
    mutating func op1Negate() {
        stack.append(ScriptNumber.negativeOne.data)
    }

    /// The input is made positive.
    mutating func opAbs() throws(ScriptError) {
        var a = try getUnaryNumericParam()
        if a.value < 0 {
            a.negate()
        }
        stack.append(a.data)
    }

    /// The sign of the input is flipped.
    mutating func opNegate() throws(ScriptError) {
        var a = try getUnaryNumericParam()
        a.negate()
        stack.append(a.data)
    }

    /// 1 is added to the input.
    mutating func op1Add() throws(ScriptError) {
        var a = try getUnaryNumericParam()
        try a.add(.one)
        stack.append(a.data)
    }

    /// b is subtracted from a.
    mutating func op1Sub() throws(ScriptError) {
        var a = try getUnaryNumericParam()
        try a.add(.negativeOne)
        stack.append(a.data)
    }

    /// a is added to b.
    mutating func opAdd() throws(ScriptError) {
        var a: ScriptNumber
        let b: ScriptNumber
        (a, b) = try getBinaryNumericParams()
        try a.add(b)
        stack.append(a.data)
    }

    /// b is subtracted from a.
    mutating func opSub() throws(ScriptError) {
        var (a, b) = try getBinaryNumericParams()
        b.negate()
        try a.add(b)
        stack.append(a.data)
    }

    /// If both a and b are not 0, the output is 1. Otherwise 0.
    mutating func opBoolAnd() throws(ScriptError) {
        let (a, b) = try getBinaryNumericParams()
        stack.append(ScriptBool(a != .zero && b != .zero).data)
    }

    /// If a or b is not 0, the output is 1. Otherwise 0.
    mutating func opBoolOr() throws(ScriptError) {
        let (a, b) = try getBinaryNumericParams()
        stack.append(ScriptBool(a != .zero || b != .zero).data)
    }

    /// If the input is 0 or 1, it is flipped. Otherwise the output will be 0.
    mutating func opNot() throws(ScriptError) {
        let a = try getUnaryNumericParam()
        stack.append(ScriptBool(a == .zero).data)
    }

    /// Returns 0 if the input is 0. 1 otherwise.
    mutating func op0NotEqual() throws(ScriptError) {
        let a = try getUnaryNumericParam()
        stack.append(ScriptBool(a != .zero).data)
    }

    /// Returns 1 if the numbers are equal, 0 otherwise.
    mutating func opNumEqual() throws(ScriptError) {
        let (a, b) = try getBinaryNumericParams()
        stack.append(ScriptBool(a == b).data)
    }

    /// Same as `OP_NUMEQUAL`,  but runs `OP_VERIFY` afterward.
    mutating func opNumEqualVerify() throws(ScriptError) {
        try opNumEqual()
        try opVerify()
    }

    /// Returns 1 if the numbers are not equal, 0 otherwise.
    mutating func opNumNotEqual() throws(ScriptError) {
        let (a, b) = try getBinaryNumericParams()
        stack.append(ScriptBool(a != b).data)
    }

    /// Returns 1 if a is greater than b, 0 otherwise.
    mutating func opGreaterThan() throws(ScriptError) {
        let (a, b) = try getBinaryNumericParams()
        stack.append(ScriptBool(a.value > b.value).data)
    }

    /// Returns 1 if a is greater than or equal to b, 0 otherwise.
    mutating func opGreaterThanOrEqual() throws(ScriptError) {
        let (a, b) = try getBinaryNumericParams()
        stack.append(ScriptBool(a.value >= b.value).data)
    }

    /// Returns 1 if a is less than b, 0 otherwise.
    mutating func opLessThan() throws(ScriptError) {
        let (a, b) = try getBinaryNumericParams()
        stack.append(ScriptBool(a.value < b.value).data)
    }

    /// Returns 1 if a is less than or equal to b, 0 otherwise.
    mutating func opLessThanOrEqual() throws(ScriptError) {
        let (a, b) = try getBinaryNumericParams()
        stack.append(ScriptBool(a.value <= b.value).data)
    }

    /// Returns 1 if x is within the specified range (left-inclusive), 0 otherwise.
    mutating func opWithin() throws(ScriptError) {
        let (a, min, max) = try getTernaryNumericParams()
        stack.append(ScriptBool(min.value <= a.value && a.value < max.value).data)
    }

    /// Returns the smaller of a and b.
    mutating func opMin() throws(ScriptError) {
        let (a, b) = try getBinaryNumericParams()
        stack.append((a.value < b.value ? a : b).data)
    }

    /// Returns the larger of a and b.
    mutating func opMax() throws(ScriptError) {
        let (a, b) = try getBinaryNumericParams()
        stack.append((a.value > b.value ? a : b).data)
    }
}
