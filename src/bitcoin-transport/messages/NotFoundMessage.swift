import Foundation

package import struct BinaryParsing.ParserSpan
package import struct BinaryParsing.ParsingError // Internal
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter
public import struct BitcoinCrypto.VarInt // Internal

/// `notfound` is a response to a `getdata`, sent if any requested data items could not be relayed, for example, because the requested transaction was not in the memory pool or relay set.
/// Payload (maximum 50,000 entries, which is just over 1.8 megabytes).
public struct NotFoundMessage: Equatable {
    public init(items: [InventoryItem]) {
        self.items = items
    }

    public let items: [InventoryItem]
}

extension NotFoundMessage: BinaryCodable {
    public enum ParseError: Error {
        /// Maximum inventory items is 50,000.
        case tooManyItems
    }

    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let itemCount = try VarInt.count(parsing: &input)
        guard itemCount <= 50_000 else {
            throw ParsingError(userError: ParseError.tooManyItems)
        }
        var items = [InventoryItem]()
        for _ in 0..<itemCount {
            let item = try InventoryItem(parsing: &input)
            items.append(item)
        }
        self.items = items
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(VarInt(items.count))
        // TODO-016: Add fixed-size binary encoding protocol for size counting
        for item in items {
            counter.count(item)
        }
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        try VarInt(items.count).encode(into: &out)
        for item in items {
            try item.encode(into: &out)
        }
    }
}
