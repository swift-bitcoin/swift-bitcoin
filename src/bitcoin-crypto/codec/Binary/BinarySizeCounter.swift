/// Pre-calculates a binary size by accumulating the byte count of values.
package struct BinarySizeCounter {
    /// Initializes a size counter at zero bytes.
    package init() {}

    /// The accumulated encoded data length, in bytes.
    package private(set) var size = 0

    /// Accumulates an explicit size in bytes.
    package mutating func countSize(_ size: Int) {
        self.size += size
    }

    /// Counts the memory footprint of the primitive type, in bytes.
    package mutating func count<T: FixedWidthInteger>(_ type: T.Type) {
        countSize(MemoryLayout<T>.size)
    }

    /// Counts the variable length of the data assuming it will be encoded with a variable integer as the element count prefix.
    package mutating func count(_ data: Span<UInt8>, variable: Bool = false) {
        if variable {
            count(VarInt(data.count))
        }
        countSize(data.count)
    }

    package mutating func count(_ data: [UInt8], variable: Bool = false) {
        count(data.span, variable: variable)
    }

    package mutating func count<T: BinaryEncodable>(_ value: T) {
        count(value, format: nil)
    }

    package mutating func count<T: BinaryEncodable>(_ value: T, format: T.BinaryFormat?) {
        value.countBytes(into: &self, format: format)
    }
}
