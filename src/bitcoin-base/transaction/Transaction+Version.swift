import Foundation

package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

extension Transaction {
    /// The version of a ``Transaction``.
    ///
    /// Version 2 transactions enable use of relative lock times.
    public struct Version: RawRepresentable, Hashable, Comparable, Sendable {
        /// Creates a version from its numeric value.
        ///
        /// - Returns: `nil` unless `rawValue` fits the field's 32 bits: `0...UInt32.max`.
        public init?(rawValue: Int) {
            guard (0...Int(UInt32.max)).contains(rawValue) else { return nil }
            self.init(rawValue)
        }

        private init(_ rawValue: Int) {
            self.rawValue = rawValue
        }

        /// The numeric version.
        public let rawValue: Int

        /// Whether one version is lower than another.
        public static func < (lhs: Transaction.Version, rhs: Transaction.Version) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        /// Transaction version 0.
        ///
        /// Used in BIP325 (signet)
        package static let v0 = Self(0)

        /// Transaction version 1.
        public static let v1 = Self(1)

        /// BIP68 - Transaction version 2.
        public static let v2 = Self(2)

        /// BIP431 - Transaction version 3 (TRUC).
        public static let v3 = Self(3)

        /// The version for new transactions: ``v2``.
        public static let current = Self.v2
        /// The lowest version that's standard for relay: ``v1``.
        package static let minStandard = Self.v1

        /// The highest version that's standard for relay: ``v3``.
        package static let maxStandard = Self.v3
    }
}

/// Binary data extensions.
extension Transaction.Version: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let rawValue = try UInt32(parsingLittleEndian: &input)
        self.init(Int(rawValue))
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt32.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(UInt32(rawValue), as: UInt32.self, .littleEndian)
    }
}
