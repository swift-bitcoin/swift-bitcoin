/// A fee rate, in satoshis per 1,000 virtual bytes (sat/kvB), as Bitcoin Core's `CFeeRate`.
///
/// Policy rates, such as the dust relay fee, and the rates in BIP133 `feefilter` messages are per 1,000 virtual
/// bytes. Wallets usually show rates per virtual byte (sat/vB): 1 sat/vB is 1,000 sat/kvB.
///
/// ```swift
/// let rate = FeeRate(satoshisPerVirtualByte: 2)
/// let fee = rate.fee(forVirtualSize: tx.virtualSize)
/// ```
///
/// Like an ``Amount``, a rate can be any 64-bit value, including a negative one: a peer can send one, and validation
/// decides what to do with it.
@frozen public struct FeeRate: Sendable, Hashable, Comparable {
    /// Creates a fee rate of `satoshisPerKilovirtualByte` satoshis per 1,000 virtual bytes.
    @inlinable public init(satoshisPerKilovirtualByte: Amount) {
        self.satoshisPerKilovirtualByte = satoshisPerKilovirtualByte
    }

    /// Creates a fee rate of `satoshisPerVirtualByte` satoshis per virtual byte.
    ///
    /// Traps if the rate per 1,000 virtual bytes doesn't fit in 64 bits.
    public init(satoshisPerVirtualByte: Amount) {
        satoshisPerKilovirtualByte = Amount(rawValue: satoshisPerVirtualByte.rawValue * Self.virtualBytesPerUnit)
    }

    /// The rate, in satoshis per 1,000 virtual bytes.
    public var satoshisPerKilovirtualByte: Amount

    /// The fee for `virtualSize` virtual bytes at this rate, rounded up (Bitcoin Core's `CFeeRate::GetFee`).
    ///
    /// A negative rate gives a fee of at least one satoshi below zero for a non-empty size, as in Bitcoin Core. A fee
    /// too large for 64 bits is clamped.
    ///
    /// - Precondition: `virtualSize` is not negative.
    public func fee(forVirtualSize virtualSize: Int) -> Amount {
        precondition(virtualSize >= 0)
        let rate = satoshisPerKilovirtualByte.rawValue
        if rate == 0 { return .zero }

        // rate * size / 1,000, rounded up. The product of two 64-bit values always fits in 128 bits.
        let (quotient, remainder) = (Int128(rate) * Int128(virtualSize)).quotientAndRemainder(
            dividingBy: Int128(Self.virtualBytesPerUnit))
        let fee = Amount(rawValue: Int64(clamping: remainder > 0 ? quotient + 1 : quotient))

        if fee == .zero && virtualSize != 0 && rate < 0 {
            return -1
        }
        return fee
    }

    /// Whether `lhs` is a lower rate than `rhs`.
    @inlinable public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.satoshisPerKilovirtualByte < rhs.satoshisPerKilovirtualByte
    }

    /// No fee.
    public static let zero = Self(satoshisPerKilovirtualByte: .zero)

    /// The virtual bytes a rate is expressed per.
    static let virtualBytesPerUnit: Int64 = 1_000
}

extension FeeRate: CustomStringConvertible {
    /// The rate, such as "3000 sat/kvB".
    public var description: String { "\(satoshisPerKilovirtualByte) sat/kvB" }
}
