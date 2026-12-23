import Foundation

package import struct BinaryParsing.ParserSpan
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter

/// The output of a ``Transaction``. While unspent also referred to as a _coin_.
public struct TransactionOutput: Equatable, Sendable {
    /// Creates an output out of an amount (value) and a locking script.
    /// - Parameters:
    ///   - value: A Satoshi amount represented by this output.
    ///   - script: The script encumbering the specified value.
    public init(value: Amount, script: Script = .empty) {
        self.value = value
        self.script = script
    }

    /// The amount in _satoshis_ encumbered by this output.
    public var value: Amount

    /// The script that locks this output.
    public var script: Script
}

/// Binary codable extensions.
extension TransactionOutput: BinaryCodable {
    package enum BinaryFormat {
        case valueOnly
    }

    package init(parsing input: inout ParserSpan, format: BinaryFormat?) throws {
        value = Amount(rawValue: try Int64(parsingLittleEndian: &input))
        if format == .valueOnly {
            preconditionFailure("Cannot parse an amount into a transaction output without a script.")
        } else {
            script = try .init(parsing: &input, format: .prefixed)
        }
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: BinaryFormat?) {
        counter.count(Int64.self)
        if format != .valueOnly {
            script.countBytes(into: &counter, format: .prefixed)
        }
    }

    package func encode(into out: inout OutputRawSpan, format: BinaryFormat?) throws {
        out.append(value.rawValue, as: Int64.self, .littleEndian)
        if format != .valueOnly {
            try script.encode(into: &out, format: .prefixed)
        }
    }
}
