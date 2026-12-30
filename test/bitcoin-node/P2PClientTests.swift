#if Server // Exercises Server-trait (swift-nio et al.) functionality: unavailable on WebAssembly.
    import BitcoinBlockchain
    import BitcoinCrypto
    import BitcoinTransport
    import Logging
    import NIOCore
    import NIOPosix
    import Testing

    @testable import BitcoinNode

    /// A peer's failure ends that peer, never the node (TODO-087): `run()` returns instead of throwing, which would shut
    /// down the node's service group, and the peer is removed.
    @Suite(.timeLimit(.minutes(1)))
    struct P2PClientTests {
        static func makeNode() async throws -> NodeService {
            await NodeService(
                blockchain: try await .init(params: .swiftTesting), config: .init(keepAliveFrequency: nil))
        }

        @Test("A refused connection ends the peer without failing the service")
        func connectionRefused() async throws {
            let node = try await Self.makeNode()
            // Bind and close a port, so nothing listens on it.
            let server = try await ServerBootstrap(group: MultiThreadedEventLoopGroup.singleton)
                .bind(host: "127.0.0.1", port: 0).get()
            let port = try #require(server.localAddress?.port)
            try await server.close()

            let client = await P2PClient(
                eventLoopGroup: MultiThreadedEventLoopGroup.singleton, node: node, logger: Logger(label: "test"),
                host: "127.0.0.1", port: port)
            try await client.run()
            #expect(await node.removePeer(client.peerID) == false) // Already removed
        }

        @Test("A peer on another network is disconnected without failing the service")
        func wrongMagicBytes() async throws {
            let node = try await Self.makeNode()
            let otherMagic = NodeNetwork.mainnet.magicBytes
            #expect(await node.config.network.magicBytes != otherMagic)
            let message = NetworkMessage(.verack, magicBytes: otherMagic).serialized

            let server = try await ServerBootstrap(group: MultiThreadedEventLoopGroup.singleton)
                .childChannelInitializer { channel in
                    channel.eventLoop.makeCompletedFuture {
                        try channel.pipeline.syncOperations.addHandler(SendOnConnect(bytes: message))
                    }
                }
                .bind(host: "127.0.0.1", port: 0).get()
            defer { server.close(promise: nil) }
            let port = try #require(server.localAddress?.port)

            let client = await P2PClient(
                eventLoopGroup: MultiThreadedEventLoopGroup.singleton, node: node, logger: Logger(label: "test"),
                host: "127.0.0.1", port: port)
            try await client.run()
            #expect(await node.removePeer(client.peerID) == false) // Already removed
        }
    }

    /// Writes `bytes` to each connection as soon as it's made.
    private final class SendOnConnect: ChannelInboundHandler, Sendable {
        typealias InboundIn = ByteBuffer
        typealias OutboundOut = ByteBuffer

        init(bytes: [UInt8]) { self.bytes = bytes }
        let bytes: [UInt8]

        func channelActive(context: ChannelHandlerContext) {
            context.writeAndFlush(wrapOutboundOut(context.channel.allocator.buffer(bytes: bytes)), promise: nil)
            context.fireChannelActive()
        }
    }
#endif
