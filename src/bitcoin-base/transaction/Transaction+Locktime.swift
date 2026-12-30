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
            guard let rawValue32 = UInt32(exactly: rawValue) else { return nil }
            self.init(unchecked: rawValue32)
        }

        package init(unchecked rawValue32: UInt32) {
            self.rawValue32 = rawValue32
        }

        /// Creates a lock time from its 32-bit numeric value, which may exceed `Int` on 32-bit platforms such as
        /// WebAssembly.
        public init(rawValue32: UInt32) {
            self.init(unchecked: rawValue32)
        }

        /// The lock time value as the wire format stores it.
        ///
        /// Stored in 32 bits whatever the platform's `Int`, so the latest time lock time fits on 32-bit platforms too.
        package let rawValue32: UInt32

        /// The numeric lock time value.
        ///
        /// Traps on 32-bit platforms for a value outside `Int`'s range, such as ``maxClock``.
        public var rawValue: Int { Int(rawValue32) }

        /// The block height the transaction is locked until, or `nil` if the lock time is a time.
        public var blockHeight: Int? {
            guard rawValue32 <= Self.maxBlock.rawValue32 else {
                return nil
            }
            return rawValue
        }

        /// The time the transaction is locked until, in seconds since 1970, or `nil` if the lock time is a block
        /// height.
        ///
        /// The time is compared with the median time of the past 11 blocks (BIP113).
        ///
        /// Traps on 32-bit platforms for a time past 2038 (which is outside `Int`'s range there).
        public var secondsSince1970: Int? {
            guard let seconds = secondsSince1970Value else { return nil }
            return Int(seconds)
        }

        /// The time lock time in seconds since 1970, in 64 bits whatever the platform's `Int`, or `nil` if the lock
        /// time is a block height.
        package var secondsSince1970Value: Int64? {
            guard rawValue32 >= Self.minClock.rawValue32 else {
                return nil
            }
            return Int64(rawValue32)
        }

        /// Zero: no lock time.
        public static let disabled = Self(unchecked: 0)
        /// The lowest block height lock time: 1.
        public static let minBlock = Self(unchecked: 1)
        /// The highest block height lock time: 499,999,999.
        public static let maxBlock = Self(unchecked: minClock.rawValue32 - 1)
        /// The earliest time lock time: 500,000,000 seconds since 1970, in November 1985.
        public static let minClock = Self(unchecked: 500_000_000)
        /// The latest time lock time: `UInt32.max` seconds since 1970, in February 2106.
        public static let maxClock = Self(unchecked: .max)
    }
}

extension Transaction.Locktime {
    /// Explicit rather than `RawRepresentable`'s default, which reads ``rawValue`` and so would trap on 32-bit
    /// platforms for a value outside `Int`'s range, such as ``maxClock``.
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.rawValue32 == rhs.rawValue32 }

    /// Explicit rather than `RawRepresentable`'s default, which reads ``rawValue`` and so would trap on 32-bit
    /// platforms for a value outside `Int`'s range, such as ``maxClock``.
    public func hash(into hasher: inout Hasher) { hasher.combine(rawValue32) }
}

/// Binary data extensions.
extension Transaction.Locktime: BinaryCodable {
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
