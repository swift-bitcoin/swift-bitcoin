public import struct BitcoinBase.SighashType

extension PartiallySignedTransaction.Input {
    /// The sighash type that an input's signatures must have: the value of its `PSBT_IN_SIGHASH_TYPE` field.
    ///
    /// ```swift
    /// psbt[input: 0].sighashType = .sighash(.singleAnyCanPay)
    /// psbt[input: 0].sighashType = .default  // SIGHASH_DEFAULT, for Schnorr signatures
    /// psbt[input: 0].sighashType = nil       // No field: signers use their default.
    /// ```
    ///
    /// BIP174 lets the field hold any 32-bit value, so values that aren't sighash types are kept as
    /// ``unknown(_:)``; signers refuse to sign with them. Two sighash types are equal when their field values are.
    public enum SighashType: RawRepresentable, Hashable, Sendable {
        /// `SIGHASH_DEFAULT`, the value 0, which only Schnorr signatures can have.
        case `default`
        /// A sighash type of both ECDSA and Schnorr signatures, as `SIGHASH_ALL`.
        case sighash(BitcoinBase.SighashType)
        /// A value that isn't a sighash type.
        case unknown(UInt32)

        /// Creates the sighash type of a field value.
        ///
        /// - Parameter rawValue: The field's value.
        public init(rawValue: UInt32) {
            if rawValue == 0 {
                self = .default
            } else if let byte = UInt8(exactly: rawValue), let sighashType = BitcoinBase.SighashType(byte) {
                self = .sighash(sighashType)
            } else {
                self = .unknown(rawValue)
            }
        }

        /// The field's value.
        public var rawValue: UInt32 {
            switch self {
            case .default: 0
            case .sighash(let sighashType): UInt32(sighashType.value)
            case .unknown(let value): value
            }
        }

        /// Whether two sighash types have the same field value, so that `.unknown(1)` equals `.sighash(.all)`.
        public static func == (lhs: Self, rhs: Self) -> Bool { lhs.rawValue == rhs.rawValue }

        /// Hashes the field value, the one ``==(_:_:)`` compares.
        public func hash(into hasher: inout Hasher) { hasher.combine(rawValue) }
    }
}
