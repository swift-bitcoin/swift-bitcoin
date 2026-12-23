import Foundation

package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

extension Transaction {
    /// Lock time value for a ``Transaction``. If less than 500,000,000 is interpreted as the minimum block height at which the transaction is unlocked. When equal or greater than 500,000,000 it represents the time (UNIX epoch) at which the transaction is unlocked. Use 0 to disable the time lock entirely.
    public struct Locktime: RawRepresentable, Hashable, Sendable {
        /// Creates a lock time from its numeric value.
        ///
        /// - Returns: `nil` unless `rawValue` fits the field's 32 bits: `0...UInt32.max`.
        public init?(rawValue: Int) {
            guard (0...Int(UInt32.max)).contains(rawValue) else { return nil }
            self.init(unchecked: rawValue)
        }

        package init(unchecked rawValue: Int) {
            self.rawValue = rawValue
        }

        /// The numeric lock time value.
        public let rawValue: Int

        /// The block height the transaction is locked until, or `nil` if the lock time is a time.
        public var blockHeight: Int? {
            guard rawValue <= Self.maxBlock.rawValue else {
                return nil
            }
            return rawValue
        }

        /// The time the transaction is locked until, in seconds since 1970, or `nil` if the lock time is a block
        /// height.
        ///
        /// The time is compared with the median time of the past 11 blocks (BIP113).
        public var secondsSince1970: Int? {
            guard rawValue >= Self.minClock.rawValue else {
                return nil
            }
            return rawValue
        }

        /// Zero: no lock time.
        public static let disabled = Self(unchecked: 0)
        /// The lowest block height lock time: 1.
        public static let minBlock = Self(unchecked: 1)
        /// The highest block height lock time: 499,999,999.
        public static let maxBlock = Self(unchecked: minClock.rawValue - 1)
        /// The earliest time lock time: 500,000,000 seconds since 1970, in November 1985.
        public static let minClock = Self(unchecked: 500_000_000)
        /// The latest time lock time: `UInt32.max` seconds since 1970, in February 2106.
        public static let maxClock = Self(unchecked: Int(UInt32.max))
    }
}

/// Binary data extensions.
extension Transaction.Locktime: BinaryCodable {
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
