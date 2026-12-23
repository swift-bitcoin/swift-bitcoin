import Foundation

package import protocol BitcoinCrypto.BinaryEncodable
package import struct BitcoinCrypto.BinarySizeCounter

/// A boolean value in the context of SCRIPT execution.
package struct ScriptBool: Equatable, Sendable {
    package static let `false` = Self(false)
    package static let `true` = Self(true)

    package let value: Bool

    package init(_ value: Bool) {
        self.value = value
    }

    package func and(_ b: ScriptBool) -> ScriptBool {
        Self(value && b.value)
    }
}

extension ScriptBool: BinaryEncodable {
    init(_ data: [UInt8]) {
        self.init(data.span)
    }

    init(_ data: Span<UInt8>) {
        var i = 0
        while i < data.count {
            let byte = data[i]
            if byte != 0 {
                // Negative zero: last byte is 0x80 and all preceding bytes are zero.
                value = !(i == data.count - 1 && byte == 0x80)
                return
            }
            i += 1
        }
        value = false
    }

    // Enforce `MINIMALIF` rule.
    init(minimalData: [UInt8]) throws(ScriptError) {
        try self.init(minimalData: minimalData.span)
    }

    init(minimalData: Span<UInt8>) throws(ScriptError) {
        if minimalData.isEmpty {
            value = false
        } else if minimalData.count == 1 && minimalData[0] == 1 {
            value = true
        } else {
            throw ScriptError.nonMinimalBoolean
        }
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        if value {
            counter.countSize(1)
        }
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        if value {
            out.append(1) // UInt8
        }
    }
}
