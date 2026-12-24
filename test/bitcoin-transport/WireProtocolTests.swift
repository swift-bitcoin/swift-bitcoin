import BitcoinBase
import BitcoinBlockchain
import Foundation
import Testing

@testable import BitcoinTransport

/// The public message types: what a node application that does its own I/O, or crafts its own messages, relies on.
struct WireProtocolTests {
    static let magicBytes = NodeNetwork.mainnet.magicBytes
    static let header = Block(
        previous: .zero, merkleRoot: .zero, time: Date(timeIntervalSince1970: 1), compactTarget: 0)!
    static let transaction = Transaction(ins: [.init(outpoint: .coinbase)], outs: [.init(value: 100)])

    /// Wraps `payload` in a message, frames it, and reads both back as a peer would.
    func roundTrip<P: MessagePayload>(_ payload: P) throws {
        let message = NetworkMessage(payload, magicBytes: Self.magicBytes)
        #expect(message.command == P.command)
        let bytes = message.serialized
        #expect(
            NetworkMessage.payloadSize(inHeader: bytes.prefix(NetworkMessage.headerSize)) == payload.serialized.count)
        let received = try NetworkMessage(bytes[...])
        #expect(received == message)
        #expect(received.hasValidChecksum)
        #expect(try received.decodedPayload(as: P.self) == payload)
    }

    @Test("Every payload round-trips through a framed message")
    func roundTrips() throws {
        try roundTrip(PingMessage(nonce: 42))
        try roundTrip(PongMessage(answering: PingMessage(nonce: 42)))
        try roundTrip(FeeFilterMessage(feeRate: .init(satoshisPerVirtualByte: 2)))
        try roundTrip(SendCompactMessage(highBandwidth: true, version: 2))
        try roundTrip(
            VersionMessage(
                services: [.network, .witness], timestamp: Date(timeIntervalSince1970: 1_700_000_000.5),
                receiverAddress: IPv6Address(IPv4Address.loopback), receiverPort: 8333, nonce: 7,
                startHeight: 900_000, relay: false))
        try roundTrip(GetHeadersMessage(locator: [Self.header.id], stopHash: nil))
        try roundTrip(GetHeadersMessage(locator: [], stopHash: Self.header.id))
        try roundTrip(HeadersMessage(headers: [Self.header, Self.header]))
        let item = InventoryItem(type: .witnessTransaction, hash: Self.transaction.witnessID.hash)
        try roundTrip(InventoryMessage(items: [item]))
        try roundTrip(GetDataMessage(items: [item]))
        try roundTrip(NotFoundMessage(items: [item]))
        try roundTrip(GetBlockTransactionsMessage(blockHash: Self.header.id, indices: [1, 2, 10]))
        try roundTrip(BlockTransactionsMessage(blockHash: Self.header.id, transactions: [Self.transaction]))
        var block = Self.header
        block.txs = [Self.transaction, Self.transaction]
        try roundTrip(CompactBlockMessage(block, nonce: 3))
        try roundTrip(block)
        try roundTrip(Self.transaction)
        let address = NetworkAddress(
            time: Date(timeIntervalSince1970: 1_700_000_000), services: .network, address: IPv4Address.loopback,
            port: 8333)
        try roundTrip(AddrV2Message(addresses: [address]))
    }

    @Test("A payload is decoded only from a message with its command")
    func decodedPayloadCommand() throws {
        let message = NetworkMessage(PingMessage(nonce: 1), magicBytes: Self.magicBytes)
        #expect(try message.decodedPayload(as: PongMessage.self) == nil)
        #expect(try message.decodedPayload(as: PingMessage.self)?.nonce == 1)
    }

    @Test("A corrupted payload fails the checksum")
    func checksum() throws {
        var bytes = NetworkMessage(PingMessage(nonce: 1), magicBytes: Self.magicBytes).serialized
        bytes[bytes.count - 1] ^= 1
        #expect(try !NetworkMessage(bytes[...]).hasValidChecksum)
        #expect(NetworkMessage.payloadSize(inHeader: bytes.prefix(NetworkMessage.headerSize - 1)) == nil)
    }

    @Test("A compact block for a block prefills its coinbase transaction and names the rest by short ID")
    func compactBlockForBlock() {
        var block = Self.header
        block.txs = [Self.transaction, Self.transaction, Self.transaction]
        let compactBlock = CompactBlockMessage(block, nonce: 3)
        #expect(compactBlock.header == block.header)
        #expect(compactBlock.prefilledTransactions == [.init(index: 0, transaction: Self.transaction)])
        #expect(compactBlock.shortIDs.count == 2)
        #expect(compactBlock.shortIDs.allSatisfy { $0 < 1 << 48 })
    }

    @Test("Protocol versions newer than this implementation's survive a round trip")
    func protocolVersion() throws {
        let version = VersionMessage(
            protocolVersion: .init(rawValue: 70017), services: .network, nonce: 1, startHeight: 0)
        #expect(try VersionMessage(version.serialized[...]).protocolVersion.rawValue == 70017)
        #expect(ProtocolVersion(rawValue: 70015) < .latest)
    }

    @Test("A version message without the relay field, as older nodes send, relays")
    func versionWithoutRelay() throws {
        let version = VersionMessage(services: .network, nonce: 1, startHeight: 0, relay: false)
        let parsed = try VersionMessage(version.serialized.dropLast())
        #expect(parsed.relay)
    }

    @Test("A version message's user agent is at most 256 bytes")
    func userAgentLength() throws {
        let version = VersionMessage(services: .network, nonce: 1, userAgent: "/a/", startHeight: 0)
        // Replace the 3-byte user agent with a 257-byte one.
        let prefix = version.serialized.prefix(80)
        let suffix = version.serialized.suffix(5)
        #expect(throws: DeserializationError.invalidData) {
            try VersionMessage(prefix + [0xfd, 0x01, 0x01] + [UInt8](repeating: 0x61, count: 257) + suffix)
        }
    }

    @Test("A compact blocks version too large for an Int reads as Int.max")
    func sendCompactVersion() throws {
        let message = try SendCompactMessage([1] + [UInt8](repeating: 0xff, count: 8))
        #expect(message.highBandwidth)
        #expect(message.version == .max)
    }

    @Test("Inventory types this implementation doesn't name are kept")
    func unknownInventoryType() throws {
        let item = InventoryItem(type: .init(rawValue: 0x1234), hash: Self.transaction.id.hash)
        let message = try InventoryMessage(InventoryMessage(items: [item]).serialized[...])
        #expect(message.items == [item])
    }

    @Test("A header with transactions is rejected")
    func headerWithTransactions() throws {
        let bytes = [1] + Self.header.serialized(includingWitness: false).prefix(80) + [1]
        #expect(throws: DeserializationError.invalidData) { try HeadersMessage(bytes) }
    }

    @Test("A request for no headers in particular has no stop hash")
    func stopHash() throws {
        let bytes = [UInt8]([0x80, 0x11, 0x01, 0x00, 0x00]) + [UInt8](repeating: 0, count: 32)
        let message = try GetHeadersMessage(bytes)
        #expect(message.stopHash == nil)
        #expect(message.locator.isEmpty)
        #expect(message.protocolVersion == .latest)
    }

    /// An addrv2 entry, as BIP155 lays it out.
    static func addressEntry(network: UInt8, address: [UInt8], port: [UInt8] = [0x20, 0x8d]) -> [UInt8] {
        [0x01, 0x00, 0x00, 0x00] + [0x09] + [network] + [UInt8(address.count)] + address + port
    }

    @Test("addrv2 entries follow BIP155: a length-prefixed address and a big-endian port")
    func addrV2Layout() throws {
        let message = try AddrV2Message([1] + Self.addressEntry(network: 1, address: [127, 0, 0, 1]))
        let address = try #require(message.addresses.first)
        #expect(address.time == Date(timeIntervalSince1970: 1))
        #expect(address.services == [.network, .witness])
        #expect(address.network == .ipv4)
        #expect(address.ipv4Address == .loopback)
        #expect(address.port == 8333)
    }

    @Test("addrv2 entries on unknown networks are skipped, and of the wrong length rejected")
    func addrV2Networks() throws {
        let unknown = Self.addressEntry(network: 42, address: [1, 2, 3])
        let known = Self.addressEntry(network: 2, address: [UInt8](repeating: 0, count: 15) + [1])
        let message = try AddrV2Message([2] + unknown + known)
        #expect(message.addresses.map(\.ipv6Address) == [.loopback])

        let wrongLength = Self.addressEntry(network: 1, address: [127, 0, 0])
        #expect(throws: DeserializationError.invalidData) { try AddrV2Message([1] + wrongLength) }
    }

    @Test("A network address needs the network's length")
    func networkAddressLength() {
        #expect(NetworkAddress(time: .now, services: [], network: .torV3, address: [1, 2, 3], port: 1) == nil)
        #expect(NetworkAddress(time: .now, services: [], network: .ipv4, address: [1, 2, 3, 4], port: 65_536) == nil)
        #expect(NetworkAddress(time: .now, services: [], network: .ipv4, address: [1, 2, 3, 4], port: 1) != nil)
    }

    /// A node with a peer that has sent its `version`.
    func nodeWithPeer() async throws -> (NodeService, PeerID) {
        let chain = try await BlockchainService(params: .swiftTesting)
        let node = await NodeService(blockchain: chain, config: .init(network: .regtest, keepAliveFrequency: nil))
        let id = await node.addPeer()
        let version = VersionMessage(
            services: [.network, .witness], nonce: .random(in: 1...UInt64.max), startHeight: 0)
        try await node.processMessage(NetworkMessage(version, magicBytes: NodeNetwork.regtest.magicBytes), from: id)
        return (node, id)
    }

    @Test("A malformed version message throws instead of trapping")
    func malformedVersion() async throws {
        let chain = try await BlockchainService(params: .swiftTesting)
        let node = await NodeService(blockchain: chain, config: .init(network: .regtest, keepAliveFrequency: nil))
        let id = await node.addPeer()
        await #expect(throws: NodeError.invalidPayload) {
            try await node.processMessage(
                NetworkMessage(.version, payload: [1, 2, 3], magicBytes: NodeNetwork.regtest.magicBytes), from: id)
        }
    }

    @Test("A request for transactions past the end of a block throws instead of trapping")
    func getBlockTransactionsOutOfRange() async throws {
        let (node, id) = try await nodeWithPeer()
        let genesis = await node.blockchain.genesisBlock
        let request = GetBlockTransactionsMessage(blockHash: genesis.id, indices: [0, 1])
        await #expect(throws: NodeError.invalidPayload) {
            try await node.processMessage(NetworkMessage(request, magicBytes: NodeNetwork.regtest.magicBytes), from: id)
        }
    }

    @Test("A compact block with a prefilled transaction past its end throws instead of trapping")
    func compactBlockOutOfRange() async throws {
        let (node, id) = try await nodeWithPeer()
        let compactBlock = CompactBlockMessage(
            header: Self.header, nonce: 0, shortIDs: [],
            prefilledTransactions: [.init(index: 1, transaction: Self.transaction)])
        await #expect(throws: NodeError.invalidPayload) {
            try await node.processMessage(
                NetworkMessage(compactBlock, magicBytes: NodeNetwork.regtest.magicBytes), from: id)
        }
    }

    @Test("A blocktxn with the wrong number of transactions throws instead of trapping", arguments: [0, 2])
    func blockTransactionsWrongCount(count: Int) async throws {
        let (node, id) = try await nodeWithPeer()
        let block = try await node.blockchain.generateBlock(to: Script([.return]))
        // Send a compact block with no prefilled transactions, so the node asks for the one short ID
        // and holds a pending reconstruction until blocktxn arrives.
        let compactBlock = CompactBlockMessage(block, nonce: 0, prefilledIndices: [])
        try await node.processMessage(
            NetworkMessage(compactBlock, magicBytes: NodeNetwork.regtest.magicBytes), from: id)

        let blocktxn = BlockTransactionsMessage(
            blockHash: block.id, transactions: [Transaction](repeating: block.txs[0], count: count))
        await #expect(throws: NodeError.invalidPayload) {
            try await node.processMessage(
                NetworkMessage(blocktxn, magicBytes: NodeNetwork.regtest.magicBytes), from: id)
        }
    }
}
