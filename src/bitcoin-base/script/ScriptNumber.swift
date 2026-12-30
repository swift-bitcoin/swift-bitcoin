import BinaryParsing

public import protocol BitcoinCrypto.BinaryEncodable
public import struct BitcoinCrypto.BinarySizeCounter

/// A numerical value in the context of a script execution.
///
/// From BIP62 (https://github.com/bitcoin/bips/blob/master/bip-0062.mediawiki#numbers )…
///
/// The native data type of stack elements is byte arrays, but some operations interpret arguments as integers. The used encoding is little endian with an explicit sign bit (the highest bit of the last byte). The shortest encodings for numbers are (with the range boundaries encodings given in hex).
///
/// `0`: `OP_0` (`0x00`)
/// `1`…`16`: `OP_1`…`OP_16` (`0x51`…`0x60`)
/// `-1`: `OP_1NEGATE` (`0x79`)
/// `-127`…-`2` and `17`…`127`: normal 1-byte data push (`01 FF`…`01 82` and `01 11`…`01 7F`).
/// `-32767`…`-128` and `128`…`32767`: normal 2-byte data push; (`02 FF FF`…`02 80 80` and `02 80 00`…`02 FF 7F`)
/// `-8388607`…`-32768` and `32768`…`8388607`: normal 3-byte data push; (`03 FF FF FF`…`03 00 80 80` and `03 00 80 00`…`03 FF FF 7F`)
/// `-2147483647`…`-8388608` and `8388608`…`2147483647`: normal 4-byte data push; (`04 FF FF FF FF`…`04 00 00 80 80` and `04 00 00 80 00`…`04 FF FF FF 7F`)
///
/// Any other numbers cannot be encoded.
///
/// In particular, note that zero could be encoded as `01 80` (negative zero) if using the non-shortest form is allowed.
///
public struct ScriptNumber: Equatable, Sendable {
    /// Zero.
    public static let zero = Self(unsafeValue: 0)
    /// One.
    public static let one = Self(unsafeValue: 1)
    /// Minus one.
    public static let negativeOne = Self(unsafeValue: -1)
    /// The largest number, 2³⁹ − 1, as 5 bytes can hold.
    public static let max = Self(unsafeValue: maxValue)
    /// The smallest number, −(2³⁹ − 1).
    public static let min = Self(unsafeValue: minValue)

    private static let maxValue: Int64 = 0x0000_007f_ffff_ffff
    private static let minValue: Int64 = -0x0000_007f_ffff_ffff

    /// The number's value.
    ///
    /// Stored in 64 bits whatever the platform's `Int`, as 5-byte encodings reach beyond a 32-bit `Int`.
    public private(set) var value: Int64

    /// Creates a number from an integer.
    ///
    /// - Throws: ``ScriptError/numberOverflow`` if `value` is out of the range from ``min`` to ``max``.
    public init(_ value: Int64) throws(ScriptError) {
        guard value.magnitude <= Self.maxValue else {
            throw ScriptError.numberOverflow
        }
        self.value = value
    }

    /// Creates a number from an integer.
    ///
    /// - Throws: ``ScriptError/numberOverflow`` if `value` is out of the range from ``min`` to ``max``.
    public init(_ value: Int) throws(ScriptError) {
        try self.init(Int64(value))
    }

    init(_ value: UInt8) {
        self.init(unsafeValue: Int64(value))
    }

    private init(unsafeValue value: Int64) {
        self.value = value
    }

    private var isNegative: Bool {
        value.signum() == -1
    }

    mutating func add(_ b: ScriptNumber) throws(ScriptError) {
        let newValue = value + b.value
        if newValue.magnitude > Self.maxValue {
            throw ScriptError.numberOverflow
        }
        value = newValue
    }

    mutating func negate() {
        value = -value
    }
}

extension ScriptNumber: BinaryEncodable {
    /// Creates a number from a stack element, as an operation that reads a number does.
    ///
    /// - Parameters:
    ///   - data: The element: little endian, with the sign in the top bit of the last byte.
    ///   - extendedLength: Whether to accept 5 bytes, as lock time operations do, instead of 4.
    ///   - minimal: Whether to require the shortest encoding (BIP62 rule 4): no zero padding and no negative zero.
    /// - Throws: ``ScriptError/numberOverflow`` if the element is too long, and with `minimal`,
    ///   ``ScriptError/zeroPaddedNumber`` or ``ScriptError/negativeZero``.
    public init(_ data: [UInt8], extendedLength: Bool = false, minimal: Bool = false) throws(ScriptError) {
        try self.init(data.span, extendedLength: extendedLength, minimal: minimal)
    }

    package init(_ data: Span<UInt8>, extendedLength: Bool = false, minimal: Bool = false) throws(ScriptError) {
        if data.isEmpty {
            value = 0
            return
        }
        let countLimit = extendedLength ? 5 : 4
        if data.count > countLimit {
            throw ScriptError.numberOverflow
        }
        let last = data[data.count - 1]
        let negative = last & 0b10000000 != 0

        var magnitude: Int64 = 0
        for i in 0..<data.count {
            let byte = if i == data.count - 1 { data[i] & 0b01111111 } else { data[i] }
            magnitude |= Int64(byte) << (8 * i)
        }

        // Negative zero has a special error code.
        if minimal, magnitude == 0, negative {
            throw ScriptError.negativeZero
        }

        // This would also catch negative zeroes.
        if minimal {
            // Check that the number is encoded with the minimum possible
            // number of bytes.
            //
            // If the most-significant-byte - excluding the sign bit - is zero
            // then we're not minimal. Note how this test also rejects the
            // negative-zero encoding, 0x80.
            if last & 0x7f == 0 {
                // One exception: if there's more than one byte and the most
                // significant bit of the second-most-significant-byte is set
                // it would conflict with the sign bit. An example of this case
                // is +-255, which encode to 0xff00 and 0xff80 respectively.
                // (big-endian).
                if data.count <= 1 || (data[data.count - 2] & 0x80 == 0) {
                    throw ScriptError.zeroPaddedNumber
                }
            }
        }
        value = (negative ? -1 : 1) * magnitude
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        guard value != 0 else { return }
        let magnitude = value.magnitude
        if magnitude < 0x80 {
            let signMask = UInt8(isNegative ? 0b10000000 : 0)
            let withSign = UInt8(magnitude) | signMask
            out.append(withSign)
        } else if magnitude < 0x8000 {
            let signMask = UInt16(isNegative ? 0x8000 : 0)
            let withSign = UInt16(magnitude) | signMask
            out.append(withSign, as: UInt16.self, .littleEndian)
        } else if magnitude < 0x80_0000 {
            let signMask = UInt32(isNegative ? 0x0080_0000 : 0)
            let withSign = UInt32(magnitude) | signMask
            out.append(UInt16(withSign & 0x0000_ffff), as: UInt16.self, .littleEndian)
            out.append(UInt8(withSign >> 16))
        } else if magnitude < 0x8000_0000 {
            let signMask: UInt32 = isNegative ? 0x8000_0000 : 0
            let withSign = UInt32(magnitude) | signMask
            out.append(withSign, as: UInt32.self, .littleEndian)
        } else if magnitude <= Self.maxValue.magnitude {
            let signMask: UInt64 = isNegative ? 0x0000_0080_0000_0000 : 0
            let withSign = magnitude | signMask
            out.append(UInt32(withSign & 0x0000_0000_ffff_ffff), as: UInt32.self, .littleEndian)
            out.append(UInt8(withSign >> 32))
        } else {
            fatalError("Magnitude cannot be higher than max value.")
        }
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        guard value != 0 else { return }
        let magnitude = value.magnitude
        let size =
            if magnitude < 0x80 {
                1
            } else if magnitude < 0x8000 {
                2
            } else if magnitude < 0x80_0000 {
                3
            } else if magnitude < 0x8000_0000 {
                4
            } else if magnitude <= Self.maxValue.magnitude {
                5
            } else {
                fatalError("Magnitude cannot be higher than max value.")
            }
        counter.countSize(size)
    }
}
