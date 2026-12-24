import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinTransport

/// Compact sizes in messages from peers: counts and BIP152 indexes are checked before they're used, so a malformed
/// message throws instead of trapping and crashing the node (TODO-095).
struct CompactSizeLimitTests {
    /// The largest compact size, `UInt64.max`, larger than `Int.max`.
    static let hugeCompactSize = [UInt8](repeating: 0xff, count: 9)
    /// A compact size of `Int.max`, which converts to `Int` but counts far more elements than any message has.
    static let intMaxCompactSize = [0xff] + [UInt8](repeating: 0xff, count: 7) + [0x7f]
    static let hash = [UInt8](repeating: 0, count: 32)
    static let header = Block(previous: .zero, merkleRoot: .zero, time: .now, compactTarget: 0)!.data.prefix(80)

    static func parses(_ type: (some BinaryDecodable).Type, _ payload: [UInt8]) -> Bool {
        (try? type.init(payload)) != nil
    }

    @Test("A count larger than what's left of the message throws", arguments: [hugeCompactSize, intMaxCompactSize])
    func counts(count: [UInt8]) {
        #expect(!Self.parses(InventoryMessage.self, count))
        #expect(!Self.parses(GetDataMessage.self, count))
        #expect(!Self.parses(NotFoundMessage.self, count))
        #expect(!Self.parses(AddrV2Message.self, count))
        #expect(!Self.parses(HeadersMessage.self, count))
        #expect(!Self.parses(GetHeadersMessage.self, [1, 0, 0, 0] + count))
        #expect(!Self.parses(BlockTransactionsMessage.self, Self.hash + count))
        #expect(!Self.parses(GetBlockTransactionsMessage.self, Self.hash + count))
        let compactBlock = Array(Self.header) + [UInt8](repeating: 0, count: 8)
        #expect(!Self.parses(CompactBlockMessage.self, compactBlock + count))
        #expect(!Self.parses(CompactBlockMessage.self, compactBlock + [0] + count))
        // A version message's user agent length, after its first 80 bytes.
        #expect(!Self.parses(VersionMessage.self, [UInt8](repeating: 0, count: 80) + count))
    }

    @Test("getheaders takes at most 101 locator hashes, as in Bitcoin Core")
    func locatorCount() throws {
        func payload(_ count: Int) -> [UInt8] {
            [1, 0, 0, 0] + VarInt(count).data + [UInt8](repeating: 0, count: 32 * (count + 1))
        }
        let message = try GetHeadersMessage(payload(GetHeadersMessage.maxLocatorCount))
        #expect(message.locator.count == 101)
        #expect(!Self.parses(GetHeadersMessage.self, payload(GetHeadersMessage.maxLocatorCount + 1)))
        #expect(!Self.parses(GetHeadersMessage.self, payload(2_000)))
    }

    @Test("BIP152 indexes are at most 16 bits")
    func differentialIndexes() throws {
        // Index differences: 0, 4 and 65,529 are indexes 0, 5 and 65,535.
        let indices = [0, 5, 65_535]
        let request = GetBlockTransactionsMessage(blockHash: .init(.zero), indices: indices)
        #expect(try GetBlockTransactionsMessage(request.data).indices == indices)
        #expect(request.data.suffix(6) == [3, 0, 4, 0xfd, 0xf9, 0xff])

        // A difference too large for an `Int`, one past 16 bits, and a sum past 16 bits.
        for differences in [Self.hugeCompactSize, [0xfe, 0x00, 0x00, 0x01, 0x00], [0xfd, 0xff, 0xff, 0x00]] {
            let count = UInt8(differences == [0xfd, 0xff, 0xff, 0x00] ? 2 : 1)
            #expect(!Self.parses(GetBlockTransactionsMessage.self, Self.hash + [count] + differences))
            // A compact block's prefilled transaction, with no short IDs.
            let compactBlock = Array(Self.header) + [UInt8](repeating: 0, count: 8) + [0]
            #expect(!Self.parses(CompactBlockMessage.self, compactBlock + [1] + differences))
        }
    }

    @Test("A compact block's prefilled transactions keep their indexes")
    func prefilledTransactions() throws {
        let tx = Transaction(ins: [.init(outpoint: .coinbase)], outs: [.init(value: 1)])
        let header = Block(previous: .zero, merkleRoot: .zero, time: .now, compactTarget: 0)!
        let block = CompactBlockMessage(
            header: header, nonce: 7, shortIDs: [1, 2],
            prefilledTransactions: [
                .init(index: 0, transaction: tx), .init(index: 3, transaction: tx),
                .init(index: 65_535, transaction: tx),
            ])
        let parsed = try CompactBlockMessage(block.data)
        #expect(parsed.prefilledTransactions.map(\.index) == [0, 3, 65_535])
        #expect(parsed.shortIDs == [1, 2])
    }
}
