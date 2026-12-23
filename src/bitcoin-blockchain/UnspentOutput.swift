package import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.TransactionOutput
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

/// An unspent transaction output (UTXO), or _coin_: the output, and when and how it was created.
public struct UnspentOutput: Equatable, Sendable {
    /// The output: its amount and script.
    public var output: TransactionOutput { out }

    /// The height of the block whose transaction created the output.
    public let height: Int

    /// Whether the output is a coinbase output, which can only be spent after ``ConsensusParams/coinbaseMaturity``
    /// confirmations.
    public let isCoinbase: Bool

    let out: TransactionOutput

    package init(_ out: TransactionOutput, height: Int = Self.mempoolHeight, isCoinbase: Bool = false) {
        precondition(height > 0 && height <= Self.mempoolHeight)
        self.out = out
        self.height = height
        self.isCoinbase = isCoinbase
    }

    var isMempool: Bool {
        height == Self.mempoolHeight
    }
    /// The height that stands for the mempool, for outputs of unconfirmed transactions.
    package static let mempoolHeight = 0x7fff_ffff
}

extension UnspentOutput: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        // Reading isCoinbase first to allow for a null marker (UInt8.max) without possible conflict of values
        isCoinbase = try UInt8(parsing: &input) != 0
        out = try .init(parsing: &input)
        height = try Int(UInt32(parsingLittleEndian: &input))
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.countSize(1) // Bool -> UInt8
        counter.count(out)
        counter.count(UInt32.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        // Saving isCoinbase first to allow for a null marker (UInt8.max) without possible conflict of values
        out.append(isCoinbase ? 1 : 0) // TODO-044: Confirm boolean encoding matches legacy encoder
        try self.out.encode(into: &out)
        out.append(UInt32(height), as: UInt32.self, .littleEndian)
    }
}

extension Optional: BinaryCodable where Wrapped == UnspentOutput {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let previousRange = input.parserRange
        let noneMarker = try UInt8(parsing: &input)
        if noneMarker == .max {
            self = nil
        } else {
            try input.seek(toRange: previousRange)
            self = try UnspentOutput(parsing: &input)
        }
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        if let self {
            counter.count(self)
        } else {
            counter.countSize(1)
        }
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        if let self {
            try self.encode(into: &out, format: nil)
        } else {
            out.append(UInt8.max)
        }
    }
}
