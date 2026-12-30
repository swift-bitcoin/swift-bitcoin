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

    actor P2PClient: Service {
        init(eventLoopGroup: any EventLoopGroup, node: NodeService, logger: Logger, host: String, port: Int) async {
            self.eventLoopGroup = eventLoopGroup
            self.node = node
            self.logger = logger
            remoteHost = host
            remotePort = port
            peerID = await node.addPeer(host: remoteHost, port: remotePort, incoming: false)
        }

        private let eventLoopGroup: any EventLoopGroup
        private let node: NodeService
        private let logger: Logger
        let remoteHost: String
        let remotePort: Int
        let peerID: PeerID

        // Status
        private(set) var localPort = Int?.none

        /// Runs the stand-by client service but does not attempt to initiate a peer-to-peer connection.
        ///
        /// A failure of the connection, such as a timeout or a peer that misbehaves, ends this one peer: it's logged and
        /// the peer removed, but `run()` doesn't throw, so it never shuts down the node's service group.
        func run() async throws {
            await withGracefulShutdownHandler {
                do {
                    try await connectToPeer()
                } catch {
                    logger.warning("P2P client for peer \(peerID) @ \(remoteHost):\(remotePort) failed: \(error)")
                    localPort = nil
                }
                await node.removePeer(peerID) // In case the connection ended before the peer was removed
            } onGracefulShutdown: { [logger] in
                logger.info("P2P client shutting down gracefully…")
            }
        }

        private func connectToPeer() async throws {
            let bootstrap = ClientBootstrap(group: eventLoopGroup)
            let magicBytes = await node.config.network.magicBytes
            let clientChannel: NIOAsyncChannel<NetworkMessage, NetworkMessage>
            do {
                clientChannel = try await bootstrap.connect(host: remoteHost, port: remotePort) { [logger] connection in
                    connection.eventLoop.makeCompletedFuture {
                        try connection.pipeline.syncOperations.addHandlers([
                            MessageToByteHandler(MessageCoder(magicBytes: magicBytes)),
                            ByteToMessageHandler(MessageCoder(magicBytes: magicBytes)),
                            DebugInboundEventsHandler(logger: logger),
                            DebugOutboundEventsHandler(logger: logger),
                        ])
                        return try NIOAsyncChannel<NetworkMessage, NetworkMessage>(
                            wrappingChannelSynchronously: connection)
                    }
                }
            } catch {
                logger.warning("Could not connect to \(remoteHost):\(remotePort)")
                logger.warning("\(error)")
                await node.removePeer(peerID)
                return
            }

            localPort = clientChannel.channel.localAddress?.port
            logger.info("P2P client @\(localPort ?? -1) connected to peer @\(remoteHost):\(remotePort) ( …")

            try await clientChannel.executeThenClose { @Sendable [logger] inbound, outbound in
                try await withThrowingDiscardingTaskGroup { [logger] group in
                    group.addTask { [peerID] in
                        await self.node.connect(peerID)
                        logger.info("Connected \(peerID)")
                        while let message = await self.node.popMessage(for: peerID) {
                            try await outbound.write(message)
                        }
                        logger.debug("Initial response messages sent for \(peerID)")
                    }
                    group.addTask { [peerID] in
                        for await message in await self.node.outgoingMessages(for: peerID).cancelOnGracefulShutdown() {
                            try await outbound.write(message)
                        }
                        try? await clientChannel.channel.close()
                        logger.debug("Done listening for spontaneous outgoing messages for \(peerID)")
                    }
                    group.addTask { [logger, peerID] in
                        do {
                            for try await message in inbound.cancelOnGracefulShutdown() {
                                do {
                                    try await self.node.processMessage(message, from: peerID)
                                } catch {
                                    logger.error("An error has occurred while processing message:\n\(error)")
                                    try await clientChannel.channel.close()

                                    // Important that we don't return or continue here as the removal of the peer happens on this task but we don't want to process any more incoming/outgoing messages once an exception occurred.
                                    break
                                }
                                // Send all queued responses
                                while let message = await self.node.popMessage(for: peerID) {
                                    guard clientChannel.channel.isActive else {
                                        logger.warning("Client channel became inactive")
                                        break // Break the loop manually as no `cancelOnGracefulShutdown()` on `while`.
                                    }
                                    try await outbound.write(message)
                                }
                            }
                        } catch let error as MessageCoder.Error {
                            // The peer broke the framing rules: drop it.
                            logger.warning("Disconnecting outgoing peer \(peerID): \(error)")
                            try? await clientChannel.channel.close()
                        }
                        // Channel was closed
                        logger.info("Removing outgoing peer \(peerID)")
                        await self.node.removePeer(peerID) // stop sibbling tasks
                    }
                }
            }
            await peerDisconnected() // Clean up, update status
        }

        private func peerDisconnected() async {
            logger.info("P2P client disconnected from remote peer \(peerID) @ \(remoteHost):\(remotePort)…")
            localPort = nil
        }
    }
#endif
