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
            guard let rawValue32 = UInt32(exactly: rawValue) else { return nil }
            self.init(rawValue32: rawValue32)
        }

        /// Creates a version from its 32-bit numeric value, which may exceed `Int` on 32-bit platforms such as
        /// WebAssembly.
        public init(rawValue32: UInt32) {
            self.rawValue32 = rawValue32
        }

        /// The version as the wire format stores it.
        ///
        /// Stored in 32 bits whatever the platform's `Int`, as a malformed transaction can carry any version bits.
        package let rawValue32: UInt32

        /// The numeric version.
        ///
        /// Traps on 32-bit platforms for a version outside `Int`'s range, which only a malformed transaction has.
        public var rawValue: Int { Int(rawValue32) }

        /// Whether one version is lower than another.
        public static func < (lhs: Transaction.Version, rhs: Transaction.Version) -> Bool {
            lhs.rawValue32 < rhs.rawValue32
        }

        /// Transaction version 0.
        ///
        /// Used in BIP325 (signet)
        package static let v0 = Self(rawValue32: 0)

        /// Transaction version 1.
        public static let v1 = Self(rawValue32: 1)

        /// BIP68 - Transaction version 2.
        public static let v2 = Self(rawValue32: 2)

        /// BIP431 - Transaction version 3 (TRUC).
        public static let v3 = Self(rawValue32: 3)

        /// The version for new transactions: ``v2``.
        public static let current = Self.v2
        /// The lowest version that's standard for relay: ``v1``.
        package static let minStandard = Self.v1

        /// The highest version that's standard for relay: ``v3``.
        package static let maxStandard = Self.v3
    }
}

extension Transaction.Version {
    /// Explicit rather than `RawRepresentable`'s default, which reads ``rawValue`` and so would trap on 32-bit
    /// platforms for a version outside `Int`'s range.
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.rawValue32 == rhs.rawValue32 }

    /// Explicit rather than `RawRepresentable`'s default, which reads ``rawValue`` and so would trap on 32-bit
    /// platforms for a version outside `Int`'s range.
    public func hash(into hasher: inout Hasher) { hasher.combine(rawValue32) }
}

/// Binary data extensions.
extension Transaction.Version: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let rawValue32 = try UInt32(parsingLittleEndian: &input)
        self.init(rawValue32: rawValue32)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt32.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(rawValue32, as: UInt32.self, .littleEndian)
    }
}
