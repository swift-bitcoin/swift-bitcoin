import BinaryParsing
import BitcoinBase
import BitcoinBlockchain
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinTransport

struct BitcoinMessageTests {
    @Test("Malformed message")
    func malformed() throws {
        let data = [UInt8]([
            0xfa, 0xbf, 0xb5, 0xda, 0x77, 0x74, 0x78, 0x69, 0x64, 0x72, 0x65, 0x6c, 0x61, 0x79, 0x00, 0x00, 0x00, 0x00,
            0x00, 0x00, 0x5d, 0xf6, 0xe0, 0xe2,
        ])
        #expect(throws: Never.self) {
            _ = try NetworkMessage(data)
        }
    }

    @Test("Headers roundtrip")
    func headersRoundtrip() throws {
        let header = Block(previous: .zero, merkleRoot: .zero, time: .now, compactTarget: 0)!
        let header1 = Block(previous: .zero, merkleRoot: .zero, time: .now, compactTarget: 0, nonce: 1)!
        let header2 = Block(previous: .zero, merkleRoot: .zero, time: .now, compactTarget: 0, nonce: 2)!
        let headers = HeadersMessage(headers: [header, header1, header2])
        let headersData = headers.data
        let headers2 = try HeadersMessage(headersData)
        #expect(headers == headers2)
    }

    @Test("Compact block")
    func compactBlock() throws {
        // Check 6-byte integer conversion first
        let val = UInt64(0x0000_ffff_ffff_ffff)
        // Keep only 6 less significant bytes.
        let part1 = UInt32(truncatingIfNeeded: val & 0xFFFF_FFFF) // lower 4 bytes
        let part2 = UInt16(truncatingIfNeeded: (val >> 32) & 0xFFFF) // next 2 bytes
        let val1 = (UInt64(part2) << 32) | UInt64(part1)
        #expect(val == val1)

        let tx = Transaction(ins: [.init(outpoint: .coinbase)], outs: [.init(value: 100)])
        let header = Block(previous: .zero, merkleRoot: .zero, compactTarget: 0)!
        let message = CompactBlockMessage(
            header: header, nonce: 0, shortIDs: [val], prefilledTransactions: [.init(index: 0, transaction: tx)])
        let messageData = message.data
        let message2 = try CompactBlockMessage(messageData)
        #expect(message == message2)
    }

    @Test("A huge payload size is rejected rather than trapping")
    func hugePayloadSize() throws {
        var header = [UInt8](repeating: 0, count: NetworkMessage.headerSize)
        header[16..<20] = [0x00, 0x00, 0x00, 0x80] // 0x8000_0000
        #if arch(x86_64) || arch(arm64)
            #expect(NetworkMessage.payloadSize(inHeader: header) == 0x8000_0000)
            #expect(throws: (any Error).self) { _ = try NetworkMessage(header) }
        #else
            #expect(NetworkMessage.payloadSize(inHeader: header) == nil)
            #expect(throws: DeserializationError.invalidData) { _ = try NetworkMessage(header) }
        #endif
    }

    @Test("An inventory type above Int32.max round-trips")
    func highBitInventoryType() throws {
        let type = InventoryType(rawValue: Int(truncatingIfNeeded: 0x8000_0000))
        let item = InventoryItem(type: type, hash: .zero)
        let data = item.data
        #expect(try InventoryItem(data) == item)
    }

    /// BIP339 WTX inventory item type 5
    @Test func witnessTxInventory() throws {
        let messagePayload = [UInt8]([
            0x02, 0x05, 0x00, 0x00, 0x00, 0x47, 0xf0, 0x48, 0xa4, 0x3a, 0xc1, 0xfe, 0x99, 0x58, 0xb7, 0x67, 0x15, 0xd2,
            0xe0, 0xaa, 0xee, 0x16, 0x1d, 0xba, 0x86, 0x6e, 0x27, 0x35, 0x1a, 0x66, 0xed, 0xcc, 0x99, 0x37, 0xb3, 0x53,
            0xc5, 0x05, 0x00, 0x00, 0x00, 0xb2, 0x4a, 0x69, 0x18, 0xc9, 0x98, 0x85, 0x81, 0x43, 0x8d, 0x55, 0xb7, 0x29,
            0xa1, 0xf7, 0x1f, 0x97, 0x6e, 0xf5, 0x16, 0xca, 0x17, 0x32, 0x89, 0xb2, 0xeb, 0x01, 0x33, 0x23, 0xda, 0xd7,
            0xfd,
        ]) // Testnet 4 transaction
        #expect(throws: Never.self) {
            _ = try InventoryMessage(messagePayload)
        }
    }
}
