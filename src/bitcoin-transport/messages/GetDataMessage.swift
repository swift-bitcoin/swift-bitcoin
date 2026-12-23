import Foundation

package import struct BinaryParsing.ParserSpan
package import struct BinaryParsing.ParsingError // Internal
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter
public import struct BitcoinCrypto.VarInt // Internal

/// `getdata` is used in response to `inv`, to retrieve the content of a specific object, and is usually sent after receiving an inv packet, after filtering known elements. It can be used to retrieve transactions, but only if they are in the memory pool or relay set - arbitrary access to transactions in the chain is not allowed to avoid having clients start to depend on nodes having full transaction indexes (which modern nodes do not).
/// Payload (maximum 50,000 entries, which is just over 1.8 megabytes).
public struct GetDataMessage: Equatable {
    public init(items: [InventoryItem]) {
        self.items = items
    }

    public let items: [InventoryItem]
}

extension GetDataMessage: BinaryCodable {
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
