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
            guard (0...Int(UInt32.max)).contains(rawValue) else { return nil }
            self.init(unchecked: rawValue)
        }

        package init(unchecked rawValue: Int) {
            self.rawValue = rawValue
        }

        /// Creates a sequence from a relative lock time specified in blocks (version 2 transactions only).
        /// - Parameter blocks: How many blocks need to be mined from the creation of the previous output.
        public init?(locktimeBlocks blocks: Int) {
            guard blocks >= Self.zeroLocktimeBlocks.rawValue && blocks <= Self.locktimeMask else {
                return nil
            }
            self.init(unchecked: blocks)
        }

        /// Creates a sequence from a relative locktime specified as a seconds interval (coin age). Use only with version 2 transactions.
        /// - Parameter seconds: How many seconds need to pass from the creation of the previous output.
        public init?(locktimeSeconds seconds: Int) {
            guard seconds >= Self.initial.rawValue && seconds <= Self.maxSeconds else {
                return nil
            }
            self.init(unchecked: Self.locktimeClockFlag | (seconds >> Self.granularity))
        }

        /// The numeric sequence value.
        public let rawValue: Int
    }
}

extension Transaction.Input.Sequence {
    public var isLocktimeDisabled: Bool {
        rawValue & Self.locktimeDisableFlag != 0
    }

    public var isLocktimeBlocks: Bool {
        rawValue & Self.locktimeClockFlag == 0
    }

    public var locktimeBlocks: Int? {
        guard !isLocktimeDisabled && isLocktimeBlocks else {
            return nil
        }
        return rawValue & Self.locktimeMask
    }

    public var locktimeSeconds: Int? {
        guard !isLocktimeDisabled && !isLocktimeBlocks else {
            return nil
        }
        return (rawValue & Self.locktimeMask) << Self.granularity
    }

    public static let initial = Self(unchecked: 0)
    public static let secondFinal = Self(unchecked: 0xffff_fffe)
    public static let final = Self(unchecked: 0xffff_ffff)
    public static let locktimeDisabled = Self(unchecked: locktimeDisableFlag)
    public static let zeroLocktimeBlocks = initial
    public static let maxLocktimeBlocks = Self(unchecked: locktimeMask)
    public static let zeroLocktimeSeconds = Self(unchecked: locktimeClockFlag)
    public static let maxLocktimeSeconds = Self(unchecked: locktimeClockFlag | locktimeMask)

    /// BIP112
    static let maxCSVArgument = 0x01_8000_0000 // 3 << 31

    private static let locktimeMask = 0xffff
    private static let locktimeClockFlag = 0x400000 // 1 << 22
    private static let locktimeDisableFlag = 0x8000_0000 // 1 << 31
    private static let granularity = 9 // Base 2 exponent: pow(2, 9) = 512 seconds
    private static let maxSeconds = locktimeMask << granularity
}

/// Binary codable extensions.
extension Transaction.Input.Sequence: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let rawValue = try UInt32(parsingLittleEndian: &input)
        self.init(unchecked: Int(rawValue))
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt32.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(UInt32(rawValue), as: UInt32.self, .littleEndian)
    }
}
