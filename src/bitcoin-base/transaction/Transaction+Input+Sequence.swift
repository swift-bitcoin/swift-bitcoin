import Foundation

package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

extension Transaction.Input {
    /// The sequence value of a ``Transaction/Input``.
    ///
    /// On version 2 transactions this field is used to indicate a lock time relative to the output being spent. Until the coin is as old as the indicated number of blocks or time interval the transaction will not be validated or mined.
    public struct Sequence: RawRepresentable, Hashable, Sendable {
        /// Creates a sequence from its numeric value.
        ///
        /// In a version 2 transaction, a value without the BIP68 disable flag is a relative lock time: prefer
        /// ``init(locktimeBlocks:)`` and ``init(locktimeSeconds:)`` for those.
        ///
        /// - Returns: `nil` unless `rawValue` fits the field's 32 bits: `0...UInt32.max`.
        public init?(rawValue: Int) {
            guard let rawValue32 = UInt32(exactly: rawValue) else { return nil }
            self.init(unchecked: rawValue32)
        }

        /// Creates a sequence from its 32-bit numeric value, which may exceed `Int` on 32-bit platforms such as
        /// WebAssembly.
        public init(rawValue32: UInt32) {
            self.init(unchecked: rawValue32)
        }

        package init(unchecked rawValue32: UInt32) {
            self.rawValue32 = rawValue32
        }

        /// Creates a sequence from a relative lock time specified in blocks (version 2 transactions only).
        /// - Parameter blocks: How many blocks need to be mined from the creation of the previous output.
        public init?(locktimeBlocks blocks: Int) {
            guard blocks >= Self.zeroLocktimeBlocks.rawValue && blocks <= Self.locktimeBlocksLimit else {
                return nil
            }
            self.init(unchecked: UInt32(blocks))
        }

        /// Creates a sequence from a relative locktime specified as a seconds interval (coin age). Use only with version 2 transactions.
        /// - Parameter seconds: How many seconds need to pass from the creation of the previous output.
        public init?(locktimeSeconds seconds: Int) {
            guard seconds >= Self.initial.rawValue && seconds <= Self.maxSeconds else {
                return nil
            }
            self.init(unchecked: Self.locktimeClockFlag | UInt32(seconds >> Self.granularity))
        }

        /// The sequence value as the wire format stores it.
        ///
        /// Stored in 32 bits whatever the platform's `Int`, so the BIP68 disable flag and the final values fit on
        /// 32-bit platforms too.
        package let rawValue32: UInt32

        /// The numeric sequence value.
        ///
        /// Traps on 32-bit platforms for a value outside `Int`'s range, such as ``final``.
        public var rawValue: Int { Int(rawValue32) }
    }
}

extension Transaction.Input.Sequence {
    /// Explicit rather than `RawRepresentable`'s default, which reads ``rawValue`` and so would trap on 32-bit
    /// platforms for a value outside `Int`'s range, such as ``final``.
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.rawValue32 == rhs.rawValue32 }

    /// Explicit rather than `RawRepresentable`'s default, which reads ``rawValue`` and so would trap on 32-bit
    /// platforms for a value outside `Int`'s range, such as ``final``.
    public func hash(into hasher: inout Hasher) { hasher.combine(rawValue32) }
}

extension Transaction.Input.Sequence {
    /// Whether the BIP68 disable flag is set, so the sequence isn't a relative lock time.
    public var isLocktimeDisabled: Bool {
        rawValue32 & Self.locktimeDisableFlag != 0
    }

    /// Whether a relative lock time would be in blocks rather than time: the BIP68 type flag isn't set.
    public var isLocktimeBlocks: Bool {
        rawValue32 & Self.locktimeClockFlag == 0
    }

    /// The relative lock time in blocks, or `nil` if the sequence isn't one.
    public var locktimeBlocks: Int? {
        guard !isLocktimeDisabled && isLocktimeBlocks else {
            return nil
        }
        return Int(rawValue32 & Self.locktimeMask)
    }

    /// The relative lock time in seconds, a multiple of 512, or `nil` if the sequence isn't one.
    public var locktimeSeconds: Int? {
        guard !isLocktimeDisabled && !isLocktimeBlocks else {
            return nil
        }
        return Int((rawValue32 & Self.locktimeMask) << Self.granularity)
    }

    /// Zero: a relative lock time of no blocks, which also opts in to replace by fee (BIP125).
    public static let initial = Self(unchecked: 0)
    /// `0xfffffffe`: no relative lock time, but the transaction's lock time applies.
    public static let secondFinal = Self(unchecked: 0xffff_fffe)
    /// `0xffffffff`: no relative lock time, and the transaction's lock time is disabled unless another input enables
    /// it.
    public static let final = Self(unchecked: 0xffff_ffff)
    /// The BIP68 disable flag alone: no relative lock time.
    public static let locktimeDisabled = Self(unchecked: locktimeDisableFlag)
    /// A relative lock time of zero blocks. Same as ``initial``.
    public static let zeroLocktimeBlocks = initial
    /// The longest relative lock time in blocks: 65,535.
    public static let maxLocktimeBlocks = Self(unchecked: locktimeMask)
    /// A relative lock time of zero seconds.
    public static let zeroLocktimeSeconds = Self(unchecked: locktimeClockFlag)
    /// The longest relative lock time in time: 65,535 × 512 seconds, about 388 days.
    public static let maxLocktimeSeconds = Self(unchecked: locktimeClockFlag | locktimeMask)

    /// The highest relative lock time in blocks: `locktimeMask`, 65,535.
    private static let locktimeBlocksLimit = 65_535
    private static let locktimeMask: UInt32 = 0xffff
    private static let locktimeClockFlag: UInt32 = 0x400000 // 1 << 22
    private static let locktimeDisableFlag: UInt32 = 0x8000_0000 // 1 << 31
    private static let granularity = 9 // Base 2 exponent: pow(2, 9) = 512 seconds
    private static let maxSeconds = locktimeBlocksLimit << granularity
}

/// Binary codable extensions.
extension Transaction.Input.Sequence: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let rawValue32 = try UInt32(parsingLittleEndian: &input)
        self.init(unchecked: rawValue32)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt32.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(rawValue32, as: UInt32.self, .littleEndian)
    }
}
