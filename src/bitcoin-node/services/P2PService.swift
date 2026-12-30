#if Server // Requires swift-nio and friends, gated by the Server trait: unavailable on WebAssembly.
    import AsyncAlgorithms
    import BitcoinTransport
    import Foundation
    import JSONRPC
    import Logging
    import NIOCore
    import NIOExtras
    import NIOPosix
    import ServiceLifecycle

    actor P2PService: Service {
        init(eventLoopGroup: any EventLoopGroup, node: NodeService, logger: Logger, host: String, port: Int) {
            self.eventLoopGroup = eventLoopGroup
            self.node = node
            self.logger = logger
            self.host = host
            self.port = port
        }

        let eventLoopGroup: any EventLoopGroup
        let node: NodeService
        let logger: Logger
        let host: String
        let port: Int

        // Status
        private(set) var listening = false

        private(set) var overallConnections = 0
        private(set) var sessionConnections = 0
        private(set) var activeConnections = 0

        private var serverChannel: NIOAsyncChannel<NIOAsyncChannel<NetworkMessage, NetworkMessage>, Never>?

        var status: StatusRPC.Result.P2PService {
            .init(
                listening: listening, host: host, port: port, overallConnections: overallConnections,
                sessionConnections: sessionConnections, activeConnections: activeConnections)
        }

        func run() async throws {
            try await withGracefulShutdownHandler {
                try await startListening()
            } onGracefulShutdown: { [logger] in
                logger.info("P2P server shutting down gracefully…")
            }
        }

        func stopListening() async throws {
            try await serverChannel?.channel.close()
            serverChannel = nil
            listening = false
            sessionConnections = 0
            activeConnections = 0
            await node.resetAddress()
        }

        private func serviceUp() async {
            listening = true
            await node.setAddress(host: host, port: port)
        }

        private func connectionMade() {
            overallConnections += 1
            sessionConnections += 1
            activeConnections += 1
        }

        private func clientDisconnected() {
            if listening {
                activeConnections -= 1
            }
        }

        private func startListening() async throws {
            // Bootstraping server channel.
            let bootstrap = ServerBootstrap(group: eventLoopGroup)
            let magicBytes = await node.config.network.magicBytes
            let serverChannel = try await bootstrap.bind(
                host: host,
                port: port
            ) { [logger] connection in
                // This closure is called for every inbound connection.
                connection.eventLoop.makeCompletedFuture {
                    try connection.pipeline.syncOperations.addHandlers([
                        ByteToMessageHandler(MessageCoder(magicBytes: magicBytes)),
                        MessageToByteHandler(MessageCoder(magicBytes: magicBytes)),
                        DebugInboundEventsHandler(logger: logger),
                        DebugOutboundEventsHandler(logger: logger),
                    ])
                    return try NIOAsyncChannel<NetworkMessage, NetworkMessage>(wrappingChannelSynchronously: connection)
                }
            }
            self.serverChannel = serverChannel

            // Accept connections
            try await withThrowingDiscardingTaskGroup { @Sendable [logger] group in
                try await serverChannel.executeThenClose { serverChannelInbound in
                    logger.info("P2P server accepting incoming connections on \(host):\(port)…")

                    await serviceUp()

                    for try await connectionChannel in serverChannelInbound.cancelOnGracefulShutdown() {
                        guard let remoteAddress = connectionChannel.channel.remoteAddress,
                            let remoteHost = remoteAddress.ipAddress,
                            let remotePort = remoteAddress.port
                        else {
                            logger.error("Could not obtain remote address.")
                            continue
                        }
                        logger.info("P2P server received incoming connection from peer @ \(remoteAddress).")

                        await connectionMade()
                        let peerID = await node.addPeer(host: remoteHost, port: remotePort)
                        group.addTask {
                            do {
                                try await connectionChannel.executeThenClose { [logger] inbound, outbound in
                                    try await withThrowingDiscardingTaskGroup { group in
                                        group.addTask {
                                            for await message in await self.node.outgoingMessages(for: peerID)
                                                .cancelOnGracefulShutdown()
                                            {
                                                try await outbound.write(message)
                                            }
                                            try? await connectionChannel.channel.close()
                                        }
                                        group.addTask { [logger] in
                                            do {
                                                for try await message in inbound.cancelOnGracefulShutdown() {
                                                    do {
                                                        try await self.node.processMessage(message, from: peerID)
                                                    } catch {
                                                        logger.error(
                                                            "An error has occurred while processing message:\n\(error)")
                                                        try await connectionChannel.channel.close()

                                                        // Important that we don't return or continue here as the removal of the peer happens on this task but we don't want to process any more incoming/outgoing messages once an exception occurred.
                                                        break
                                                    }
                                                    while let message = await self.node.popMessage(for: peerID) {
                                                        try await outbound.write(message)
                                                    }
                                                }
                                            } catch let error as MessageCoder.Error {
                                                // The peer broke the framing rules: drop it, but fall through so it's removed.
                                                logger.warning("Disconnecting incoming peer \(peerID): \(error)")
                                                try? await connectionChannel.channel.close()
                                            }
                                            // Channel was closed
                                            logger.info("Removing incoming peer \(peerID).")
                                            await self.node.removePeer(peerID) // stop sibbling tasks
                                        }
                                    }
                                }
                            } catch {
                                logger.error("An unexpected error has occurred:\n\(error)")
                            }
                            // In case the connection ended before the peer was removed
                            await self.node.removePeer(peerID)
                            // Disconnected
                            await self.clientDisconnected()
                        }
                    }
                }
            }
        }
    }
#endif
