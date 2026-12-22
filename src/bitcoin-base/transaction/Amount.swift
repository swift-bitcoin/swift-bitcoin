/// An amount of bitcoin, in satoshis, such as the value of a ``TransactionOutput``.
///
/// An amount is a plain number of satoshis: it can be negative, or more than all the bitcoin there will ever be. A
/// transaction is parsed with whatever values its outputs have, and validation then rejects the ones out of range with
/// the right error, as Bitcoin Core does with `CAmount`. Sums and differences, such as a fee before it's checked, can
/// be out of range too. Check an amount with ``isInMoneyRange``.
///
/// ```swift
/// let output = TransactionOutput(value: 50_000, script: script)
/// let fee = Amount(satoshis: 1_000)
/// let change = output.value - fee
/// ```
///
/// Arithmetic traps on overflow, like `Int`'s. Amounts in money range never overflow when added or subtracted.
@frozen public struct Amount: Sendable, Hashable, Comparable {
    /// Creates an amount of `satoshis`.
    @inlinable public init(satoshis: Int) {
        rawValue = Int64(satoshis)
    }

    /// Creates an amount from its 64-bit value, as transactions store it.
    @inlinable package init(rawValue: Int64) {
        self.rawValue = rawValue
    }

    /// The amount's value, as transactions store it.
    ///
    /// Stored in 64 bits whatever the platform's `Int`, so every amount in money range fits on 32-bit platforms too.
    @usableFromInline package var rawValue: Int64

    /// The number of satoshis.
    ///
    /// Traps on 32-bit platforms for an amount outside `Int`'s range (about 21 BTC).
    @inlinable public var satoshis: Int { Int(rawValue) }

    /// Whether the amount is between zero and ``maxMoney``, inclusive, which every output value, total and fee has to
    /// be (Bitcoin Core's `MoneyRange`).
    @inlinable public var isInMoneyRange: Bool { rawValue >= 0 && rawValue <= Self.maxMoney.rawValue }

    /// Whether `lhs` is fewer satoshis than `rhs`.
    @inlinable public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// No bitcoin.
    public static let zero = Self(rawValue: 0)

    /// The most any amount may be: 21 million bitcoin (Bitcoin Core's `MAX_MONEY`).
    ///
    /// The total supply is actually a little less, but this is the consensus limit for every amount.
    public static let maxMoney = Self(rawValue: 21_000_000 * Int64(satoshisPerBitcoin))

    /// The number of satoshis in one bitcoin.
    public static let satoshisPerBitcoin = 100_000_000
}

extension Amount: AdditiveArithmetic {
    /// The sum of two amounts.
    ///
    /// Traps if the sum doesn't fit in 64 bits, which two amounts in money range never reach.
    @inlinable public static func + (lhs: Self, rhs: Self) -> Self { Self(rawValue: lhs.rawValue + rhs.rawValue) }

    /// The difference of two amounts, such as a fee: what a transaction's inputs spend minus what its outputs pay.
    ///
    /// Traps if the difference doesn't fit in 64 bits, which two amounts in money range never reach.
    @inlinable public static func - (lhs: Self, rhs: Self) -> Self { Self(rawValue: lhs.rawValue - rhs.rawValue) }

    /// The amount with its sign flipped.
    ///
    /// Traps for the smallest 64-bit value, whose negation doesn't fit.
    @inlinable public static prefix func - (operand: Self) -> Self { Self(rawValue: -operand.rawValue) }
}

extension Amount: ExpressibleByIntegerLiteral {
    /// Creates an amount of `value` satoshis from an integer literal, such as `let fee: Amount = 1_000`.
    @inlinable public init(integerLiteral value: Int64) {
        rawValue = value
    }
}

extension Amount: CustomStringConvertible {
    /// The number of satoshis.
    public var description: String { rawValue.description }
}

extension Amount: Codable {
    /// Decodes an amount from a number of satoshis.
    public init(from decoder: any Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(Int64.self)
    }

    /// Encodes the amount as a number of satoshis.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
