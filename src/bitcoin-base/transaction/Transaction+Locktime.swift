import Foundation

package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

extension Transaction {
    /// Lock time value for a ``Transaction``. If less than 500,000,000 is interpreted as the minimum block height at which the transaction is unlocked. When equal or greater than 500,000,000 it represents the time (UNIX epoch) at which the transaction is unlocked. Use 0 to disable the time lock entirely.
    public struct Locktime: Equatable, Sendable {
        /// Creates a lock time from its numeric value.
        ///
        /// - Returns: `nil` unless `locktimeValue` fits the field's 32 bits: `0...UInt32.max`.
        public init?(_ locktimeValue: Int) {
            guard (0...Int(UInt32.max)).contains(locktimeValue) else { return nil }
            self.init(unchecked: locktimeValue)
        }

        package init(unchecked locktimeValue: Int) {
            self.locktimeValue = locktimeValue
        }

        /// The numeric lock time value.
        public let locktimeValue: Int

        public var blockHeight: Int? {
            guard locktimeValue <= Self.maxBlock.locktimeValue else {
                return nil
            }
            return locktimeValue
        }

        public var secondsSince1970: Int? {
            guard locktimeValue >= Self.minClock.locktimeValue else {
                return nil
            }
            return locktimeValue
        }

        public static let disabled = Self(unchecked: 0)
        public static let minBlock = Self(unchecked: 1)
        public static let maxBlock = Self(unchecked: minClock.locktimeValue - 1)
        public static let minClock = Self(unchecked: 500_000_000)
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
        out.append(UInt32(locktimeValue), as: UInt32.self, .littleEndian)
    }
}
