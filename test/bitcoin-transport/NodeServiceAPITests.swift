import BitcoinBase
import BitcoinBlockchain
import Testing

@testable import BitcoinTransport

/// The node's public surface, as an application that does its own I/O uses it.
struct NodeServiceAPITests {
    func makeNode() async throws -> NodeService {
        let chain = try await BlockchainService(params: .swiftTesting)
        return await NodeService(blockchain: chain, config: .init(network: .regtest, keepAliveFrequency: nil))
    }

    @Test("Peers are listed in the order they were added, until removed")
    func peers() async throws {
        let node = try await makeNode()
        let first = await node.addPeer(host: "127.0.0.1", port: 18444)
        let second = await node.addPeer(host: "::1", port: 18445, incoming: false)
        let peers = await node.peers
        #expect(peers.map(\.id) == [first, second])
        #expect(peers.map(\.host) == ["127.0.0.1", "::1"])
        #expect(peers.map(\.isIncoming) == [true, false])
        #expect(peers.allSatisfy { !$0.isHandshakeComplete && $0.version == nil })

        #expect(await node.removePeer(first))
        #expect(await !node.removePeer(first))
        #expect(await node.peer(first) == nil)
        #expect(await node.peers.map(\.id) == [second])
    }

    @Test("A peer's version is known once it sends one")
    func peerVersion() async throws {
        let node = try await makeNode()
        let id = await node.addPeer()
        let version = VersionMessage(
            services: [.network, .witness], nonce: 1, userAgent: "/Test:1.0/", startHeight: 42)
        try await node.processMessage(NetworkMessage(version, magicBytes: NodeNetwork.regtest.magicBytes), from: id)
        let peer = try #require(await node.peer(id))
        #expect(peer.version?.userAgent == "/Test:1.0/")
        #expect(peer.reportedHeight == 42)
        // The node answers an incoming peer's version with its own handshake messages.
        #expect(await node.popMessage(for: id)?.command == .version)
        #expect(await node.popMessage(for: id)?.command == .wtxidrelay)
        #expect(await node.popMessage(for: id)?.command == .sendaddrv2)
        #expect(await node.popMessage(for: id) == nil)
    }

    @Test("Connecting to a peer queues the handshake")
    func connect() async throws {
        let node = try await makeNode()
        let id = await node.addPeer(incoming: false)
        await node.connect(id)
        let version = try #require(await node.popMessage(for: id))
        #expect(version.magicBytes == NodeNetwork.regtest.magicBytes)
        let decoded = try #require(try version.decodedPayload(as: VersionMessage.self))
        #expect(decoded.protocolVersion == .latest)
        #expect(decoded.services == [.network, .witness])
    }

    @Test("Removed peers come through disconnections")
    func disconnections() async throws {
        let node = try await makeNode()
        let disconnections = await node.disconnections()
        let id = await node.addPeer()
        await node.removePeer(id)
        var iterator = disconnections.makeAsyncIterator()
        #expect(await iterator.next() == id)
    }

    @Test("A peer's outgoing messages end when it's removed")
    func outgoingMessagesEnd() async throws {
        let node = try await makeNode()
        let id = await node.addPeer()
        let messages = await node.outgoingMessages(for: id)
        await node.removePeer(id)
        var iterator = messages.makeAsyncIterator()
        #expect(await iterator.next() == nil)

        var unknown = await node.outgoingMessages(for: 99).makeAsyncIterator()
        #expect(await unknown.next() == nil)
    }

    @Test("A message before the version is a protocol error")
    func versionFirst() async throws {
        let node = try await makeNode()
        let id = await node.addPeer()
        await #expect(throws: NodeError.versionMissing) {
            try await node.processMessage(
                NetworkMessage(PingMessage(), magicBytes: NodeNetwork.regtest.magicBytes), from: id)
        }
    }
}
