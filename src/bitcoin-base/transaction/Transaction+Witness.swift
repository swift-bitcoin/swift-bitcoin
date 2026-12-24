package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.VarInt // Internal

extension Transaction {
    /// Witness data associated with a particular ``Transaction/Input``.
    ///
    /// Refer to BIP141 for more information.
    public struct Witness: Equatable, Sendable {
        /// Creates a witness from its stack elements.
        public init(_ stack: [[UInt8]]) {
            self.stack = stack
        }

        /// The list of elements that makes up this witness.
        public var stack: [[UInt8]]

        /// BIP341
        var taprootAnnex: [UInt8]? {
            // If there are at least two witness elements, and the first byte of the last element is 0x50, this last element is called annex a
            if stack.count > 1, let maybeAnnex = stack.last, let firstElem = maybeAnnex.first,
                firstElem == Self.annexTag
            {
                return maybeAnnex
            } else {
                return nil
            }
        }

        package static let reservedValueLength = 32 // Bytes

        /// The annex tag byte.
        ///
        /// Consumed externally by BitcoinBlockchain to check witness standardness.
        package static let annexTag = UInt8(0x50)

        /// The taproot leaf mask.
        ///
        /// Consumed externally by BitcoinBlockchain to check witness standardness.
        package static let taprootLeafMask: UInt8 = 0xfe

        /// The taproot leaf tapscript value.
        ///
        /// Consumed externally by BitcoinBlockchain to check witness standardness.
        package static let taprootLeafTapscript: UInt8 = 0xc0
    }
}

extension Transaction.Witness: ExpressibleByArrayLiteral {
    /// Creates a witness from a list of stack elements.
    public init(arrayLiteral stack: [UInt8]...) {
        self.init(stack)
    }
}

/// Binary data extensions.
extension Transaction.Witness: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let count = try VarInt.count(parsing: &input)
        var stack = [[UInt8]]()
        for _ in 0..<count {
            let elementLength = try VarInt.count(parsing: &input)
            let element = try [UInt8](parsing: &input, byteCount: elementLength)
            stack.append(element)
        }
        self.stack = stack
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(VarInt(stack.count))
        for e in stack {
            counter.count(e, variable: true)
        }
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        try VarInt(stack.count).encode(into: &out)
        for e in stack {
            try VarInt(e.count).encode(into: &out)
            out.append(contentsOf: e)
        }
    }
}
