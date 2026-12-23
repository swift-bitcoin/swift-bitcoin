import Foundation

package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

extension Transaction {
    /// The version of a ``Transaction``.
    ///
    /// Version 2 transactions enable use of relative lock times.
    public struct Version: Equatable, Comparable, Sendable {
        private init(_ versionValue: Int) {
            self.versionValue = versionValue
        }

        public let versionValue: Int

        public static func < (lhs: Transaction.Version, rhs: Transaction.Version) -> Bool {
            lhs.versionValue < rhs.versionValue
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

        public static let current = Self.v2
        public static let minStandard = Self.v1
        public static let maxStandard = Self.v3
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
        out.append(UInt32(versionValue), as: UInt32.self, .littleEndian)
    }
}
