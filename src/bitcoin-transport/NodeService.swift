import BitcoinCrypto
import Foundation
import Metrics
import Tracing

package import class AsyncAlgorithms.AsyncChannel
public import struct BitcoinBase.Block
public import struct BitcoinBase.BlockHash // Internal
public import struct BitcoinBase.FeeRate // Internal
public import struct BitcoinBase.Transaction // Internal
public import struct BitcoinBase.TransactionIdentifier // Internal
public import struct BitcoinBlockchain.BlockRef // Internal
public import struct BitcoinBlockchain.BlockUpdate // Internal
public import class BitcoinBlockchain.BlockchainService
public import struct BitcoinBlockchain.MultipleHeadersProcessingResult // Internal
public import struct BitcoinBlockchain.SingleHeaderProcessingResult // Internal
public import enum BitcoinBlockchain.ValidationStatus // Internal
public import struct Logging.Logger

/// A peer of a ``NodeService``, as ``NodeService/addPeer(host:port:incoming:)`` returns it.
public typealias PeerID = Int

/// A Bitcoin node's side of the peer-to-peer protocol, over whatever I/O the application provides.
///
/// A node service speaks the protocol with its peers for a `BlockchainService`: it performs the
/// handshake, keeps connections alive, syncs headers and blocks, and relays the blockchain's new blocks and
/// transactions. It does no I/O itself. For each connection, the application adds a peer with
/// ``addPeer(host:port:incoming:)``, passes the node each message from the peer with ``processMessage(_:from:)``, and
/// sends the peer the messages the node has for it:
///
/// - The node's answers to a message, and the handshake after ``connect(_:)``, wait in a queue for
///   ``popMessage(for:)``.
/// - The messages it sends on its own, such as announcements of new blocks, come through
///   ``outgoingMessages(for:)``.
///
/// When the connection ends, remove the peer with ``removePeer(_:)``.
public actor NodeService {
    private struct Metrics {
        let messagesReceived = Counter(label: "messages_received")
        let messagesSent = Counter(label: "messages_sent")
    }

    /// Creates a node service.
    ///
    /// - Parameters:
    ///   - blockchain: The blockchain the node syncs and relays for.
    ///   - config: How the node takes part in the network.
    ///   - logger: The logger for the node's events.
    public init(blockchain: BlockchainService, config: Config, logger: Logger = .init(label: "node")) async {
        await self.init(blockchain: blockchain, config: config, logger: logger, state: .initial)
    }

    /// Creates a node service with peers already known, for tests.
    package init(blockchain: BlockchainService, config: Config, logger: Logger = .init(label: "node"), state: NodeState)
        async
    {
        self.blockchain = blockchain
        self.config = config
        self.logger = logger
        self.state = state
        for id in state.peers.keys {
            peerOuts[id] = .init()
        }

        // Subscribe to blocks and transactions from the blockchain.
        // The relay task holds the channels but only weak references to `self` so the node can
        // deinitialize while subscriptions are pending — the deinit finishes the channels which ends the loops below.
        let blocks = await blockchain.subscribeToBlocks()
        let txs = await blockchain.subscribeToTransactions()
        self.blockchainBlocks = blocks
        self.blockchainTransactions = txs
        Task { [blocks, txs, weak self, blockchain] in
            await withDiscardingTaskGroup { group in
                group.addTask {
                    for await update in blocks {
                        guard let self else { return }
                        await self.handleBlockUpdate(update.block, status: update.status)
                    }
                }
                group.addTask {
                    for await tx in txs {
                        guard let self else { return }
                        await self.handleTx(tx)
                    }
                }
            }
            // Both loops have ended: the channels were finished by our deinit or the publisher.
            // Remove them from the publisher's registries — a no-op if already unsubscribed.
            await blockchain.unsubscribe(blocks)
            await blockchain.unsubscribe(txs)
        }
    }

    /// The blockchain the node syncs and relays for.
    public let blockchain: BlockchainService

    /// How the node takes part in the network.
    public let config: Config

    package let logger: Logger

    package private(set) var state: NodeState

    /// The node's peers, in the order they were added.
    public var peers: [Peer] {
        state.peers.map { Peer(id: $0.key, $0.value) }.sorted { $0.id < $1.id }
    }

    /// What the node knows about a peer, or `nil` if it has no such peer.
    public func peer(_ id: PeerID) -> Peer? {
        state.peers[id].map { Peer(id: id, $0) }
    }

    private lazy var metrics = Metrics()
    private var connectionChannels: [AsyncChannel<PeerID>] = []
    private var disconnectionChannels: [AsyncChannel<PeerID>] = []

    /// The peers whose handshake completes, from now on.
    ///
    /// The stream ends when the caller stops iterating it, or when the node service goes away.
    public func connections() -> AsyncStream<PeerID> {
        let channel = subscribeToConnections()
        return channel.stream { [weak self] in await self?.unsubscribe(channel) }
    }

    /// The peers removed, from now on.
    ///
    /// The stream ends when the caller stops iterating it, or when the node service goes away.
    public func disconnections() -> AsyncStream<PeerID> {
        let channel = subscribeToDisconnections()
        return channel.stream { [weak self] in await self?.unsubscribe(channel) }
    }

    /// Subscribes to completed handshakes, with backpressure: each send waits for the subscriber.
    package func subscribeToConnections() -> AsyncChannel<PeerID> {
        connectionChannels.append(.init())
        return connectionChannels.last!
    }

    /// Subscribes to removed peers, with backpressure: each send waits for the subscriber.
    package func subscribeToDisconnections() -> AsyncChannel<PeerID> {
        disconnectionChannels.append(.init())
        return disconnectionChannels.last!
    }

    /// Removes a subscription to completed handshakes or removed peers.
    package func unsubscribe(_ channel: AsyncChannel<PeerID>) {
        channel.finish()
        connectionChannels.removeAll(where: { $0 === channel })
        disconnectionChannels.removeAll(where: { $0 === channel })
    }

    /// Subscription to the bitcoin service's blocks channel.
    private var blockchainBlocks: AsyncChannel<BlockUpdate>

    /// Subscription to the bitcoin service's transactions channel.
    private var blockchainTransactions: AsyncChannel<Transaction>

    //private var subscriptionsTask = Task<Void, Never>?.none

    /// IP address as string.
    private var address = IPv6Address?.none

    /// Our port might not exist if peer-to-peer server is down. We can still be conecting with state.peers as a client.
    private var port = Int?.none

    /// Channel for delivering message to state.peers.
    private var peerOuts = [PeerID: AsyncChannel<NetworkMessage>]()

    /// The node's randomly generated identifier (nonce). This is sent with `version` messages.
    private let nonce = UInt64.random(in: UInt64.min...UInt64.max)

    /// Subscription to new blocks
    private var blockChannels = [AsyncChannel<Block>]()

    /// BIP152
    private var pendingBlockTxs: [BlockHash: [Transaction?]] = [:]

    /// The peer currently downloading headers from; `nil` means the peer has not been selected yet or we are close to the tip and accepting headers from all peers.
    private var headersSyncPeerID: PeerID?

    private var maxPeerID = 0

    // Blocks downloaded and being processed
    private var processingBlocks = Set<BlockHash>()

    /// Finishes the channels others subscribe to so that all concurrent iteration ends.
    isolated deinit {
        // Channels we are subscribed to
        blockchainBlocks.finish()
        blockchainTransactions.finish()

        // Our channels others are subscribed to
        for blockChannel in blockChannels {
            blockChannel.finish()
        }
        for channel in connectionChannels {
            channel.finish()
        }
        for channel in disconnectionChannels {
            channel.finish()
        }
    }

    /// Forgets the address the node listens on, when it stops listening for incoming connections.
    ///
    /// The node then tells peers it has no address.
    public func resetAddress() {
        address = nil
        port = nil
    }

    /// Sets the address the node listens on for incoming connections, which it tells peers in its `version`.
    ///
    /// - Parameters:
    ///   - host: An IPv4 or IPv6 address. Anything else, such as a host name, is sent as the unspecified address.
    ///   - port: The port.
    public func setAddress(host: String, port: Int) {
        self.address = IPv6Address.fromHost(host)
        self.port = port
    }

    /// Sends a ping to each peer.
    package func pingAll() async {
        await withDiscardingTaskGroup {
            for id in state.peers.keys {
                $0.addTask {
                    await self.sendPingTo(id)
                }
            }
        }
    }

    /*
    /// Request headers from peers.
    public func requestHeaders() async {
        let maxHeight = state.peers.values.reduce(-1) { max($0, $1.height) }
        let ourHeight = await blockchain.headerHeight
        guard maxHeight > ourHeight,
              let (id, _) = state.peers.filter({ $0.value.height == maxHeight }).randomElement() else {
            return
        }
        await requestHeaders(id)
    }
     */

    /// Adds a peer for a new connection.
    ///
    /// For a connection this node started, call ``connect(_:)`` next to start the handshake. On a connection the peer
    /// started, the peer sends its `version` first.
    ///
    /// - Parameters:
    ///   - host: The peer's host, such as an IPv4 or IPv6 address.
    ///   - port: The peer's port.
    ///   - incoming: Whether the peer started the connection.
    /// - Returns: The peer's identifier, for the node's other methods.
    public func addPeer(host: String = "0.0.0.0", port: Int = 0, incoming: Bool = true) -> PeerID {
        let id = maxPeerID
        maxPeerID += 1
        state.peers[id] = PeerState(address: IPv6Address.fromHost(host), host: host, port: port, incoming: incoming)
        peerOuts[id] = .init()
        return id
    }

    /// Removes all peers, or only those that started their connections.
    public func removeAllPeers(incomingOnly: Bool = false) async {
        for id in state.peers.keys {
            if incomingOnly, !state.peers[id]!.incoming {
                continue
            }
            await removePeer(id)
        }
    }

    /// Removes a peer, when its connection ends, and ends its ``outgoingMessages(for:)``.
    ///
    /// Removing a peer that's already gone does nothing, so every path that ends a connection can call this.
    ///
    /// - Returns: Whether the node had the peer.
    @discardableResult public func removePeer(_ id: PeerID) async -> Bool {
        guard state.peers[id] != nil else { return false }

        // Notify subscriber that peer was disconnected
        await withDiscardingTaskGroup { g in
            for channel in disconnectionChannels {
                g.addTask {
                    await channel.send(id)
                }
            }
        }

        if headersSyncPeerID == id {
            headersSyncPeerID = nil
        }
        state.peers[id]?.nextPingTask?.cancel()
        state.peers[id]?.checkPongTask?.cancel()
        peerOuts[id]?.finish()
        peerOuts.removeValue(forKey: id)
        state.peers.removeValue(forKey: id)
        return true
    }

    /// The messages the node sends a peer on its own, such as announcements of new blocks and transactions.
    ///
    /// Send each to the peer as it comes. Iterate the stream once per peer: messages go to one iterator. The stream
    /// ends when the peer is removed, or when it stops answering pings, which means the connection should end.
    public func outgoingMessages(for id: PeerID) -> AsyncStream<NetworkMessage> {
        guard let channel = peerOuts[id] else { return AsyncStream { $0.finish() } }
        return channel.stream {}
    }

    /// The channel of a peer's spontaneous messages, with backpressure: each send waits for the subscriber.
    package func channel(for id: PeerID) -> AsyncChannel<NetworkMessage> {
        precondition(state.peers[id] != nil)
        return peerOuts[id]!
    }

    /// The blocks the node relays, from now on: each new tip of the blockchain's best chain.
    ///
    /// The stream ends when the caller stops iterating it, or when the node service goes away.
    public func blocks() -> AsyncStream<Block> {
        let channel = subscribeToBlocks()
        return channel.stream { [weak self] in await self?.unsubscribe(channel) }
    }

    /// Subscribes to relayed blocks, with backpressure: each send waits for the subscriber.
    package func subscribeToBlocks() -> AsyncChannel<Block> {
        blockChannels.append(.init())
        return blockChannels.last!
    }

    /// Removes a subscription to relayed blocks.
    package func unsubscribe(_ channel: AsyncChannel<Block>) {
        channel.finish()
        blockChannels.removeAll(where: { $0 === channel })
    }

    /// Starts the handshake with a peer on a connection this node started: queues its `version`, `wtxidrelay` and
    /// `sendaddrv2` for ``popMessage(for:)``.
    ///
    /// Does nothing for a peer that started the connection.
    public func connect(_ id: PeerID) async {
        guard let peer = state.peers[id], peer.outgoing else { return }

        let versionMessage = await makeVersion(for: id)

        enqueue(.version, payload: versionMessage.data, to: id)
        enqueue(.wtxidrelay, to: id)
        enqueue(.sendaddrv2, to: id)
    }

    /// Takes the next message the node has queued for a peer: its answers to the peer's messages, in order.
    ///
    /// After ``connect(_:)`` and after each ``processMessage(_:from:)``, send the peer every queued message, until
    /// this returns `nil`.
    public func popMessage(for id: PeerID) -> NetworkMessage? {
        guard let peer = state.peers[id], !peer.outbox.isEmpty else { return nil }
        return state.peers[id]!.outbox.removeFirst()
    }

    /// Sends a ping to a peer, and disconnects it if no pong comes in time.
    package func sendPingTo(_ id: PeerID, useQueue: Bool = false) async {
        guard let peer = state.peers[id], peer.lastPingNonce == nil else { return }

        // Prepare pong check
        state.peers[id]?.checkPongTask = Task.detached { [weak self, pongTolerance = config.pongTolerance] in
            do {
                try await Task.sleep(nanoseconds: UInt64(pongTolerance) * 1_000_000_000)
            } catch { return }
            guard !Task.isCancelled, let self else { return }
            if let peer = await self.state.peers[id], peer.lastPingNonce != nil {
                await peerOuts[id]?.finish() // Trigger disconnection
            }
        }

        // Send ping
        let ping = PingMessage()
        state.peers[id]?.lastPingNonce = ping.nonce
        if useQueue {
            enqueue(.ping, payload: ping.data, to: id)
        } else {
            await send(.ping, payload: ping.data, to: id)
        }
    }

    /// Processes a message from a peer.
    ///
    /// The node may answer: send the peer what ``popMessage(for:)`` then returns.
    ///
    /// - Throws: ``NodeError`` when the peer broke the protocol, or sent a block the blockchain couldn't accept.
    ///   Disconnect the peer.
    public func processMessage(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        // Explicitly start a new root trace per network message. The span's closure throws untyped errors, so the
        // node's error comes back as a result.
        let result = await withSpan("p2p.\(message.command)", context: .topLevel, ofKind: .server) { span in
            span.attributes["p2p.peer.id"] = id
            span.attributes["p2p.command"] = message.command.rawValue
            do throws(NodeError) {
                try await processMessagePrivate(message, from: id)
                return Result<Void, NodeError>.success(())
            } catch {
                span.recordError(error)
                return .failure(error)
            }
        }
        try result.get()
    }

    /// Process an incoming message from a peer. This will sometimes result in sending out one or more messages back to the peer. The function will ultimately create a child task per message sent.
    private func processMessagePrivate(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        logger.info("Received \(message.command) (\(message.binarySize)) from \(id)")
        metrics.messagesReceived.increment()
        // Postpone the next ping
        state.peers[id]?.nextPingTask?.cancel()
        if let keepAliveFrequency = config.keepAliveFrequency {
            state.peers[id]?.nextPingTask = Task.detached { [weak self] in
                do {
                    try await Task.sleep(nanoseconds: UInt64(keepAliveFrequency) * 1_000_000_000)
                } catch { return }
                guard !Task.isCancelled, let self else { return }
                await self.sendPingTo(id)
            }
        }

        guard let peer = state.peers[id] else { return }

        // First message must always be `version`.
        if peer.version == nil, message.command != .version {
            throw NodeError.versionMissing
        }

        switch message.command {
        case .version:
            try await processVersion(message, from: id)
        case .wtxidrelay:
            try processWTXIDRelay(from: id)
        case .sendaddrv2:
            try processSendAddrV2(from: id)
        case .verack:
            try await processVerack(from: id)
        case .sendcmpct:
            try processSendCompact(message, from: id)
        case .feefilter:
            try processFeeFilter(message, from: id)
        case .ping:
            try await processPing(message, from: id)
        case .pong:
            try processPong(message, from: id)
        case .getheaders:
            try await processGetHeaders(message, from: id)
        case .headers:
            try await processHeaders(message, from: id)
        case .sendheaders:
            try await processSendHeaders(from: id)
        case .block:
            try await processBlock(message, from: id)
        case .getdata:
            try await processGetData(message, from: id)
        case .cmpctblock:
            try await processCompactBlock(message, from: id)
        case .inv:
            try await processInventory(message, from: id)
        case .tx:
            try await processTx(message, from: id)
        case .getblocktxn:
            try await processGetBlockTxs(message, from: id)
        case .blocktxn:
            try await processBlockTxs(message, from: id)
        case .getaddr, .addrv2, .notfound, .addr, .getblocks, .unknown:
            break
        }
    }

    private func sendTx(_ tx: Transaction, to id: PeerID) async {
        guard state.peers[id] != nil else { return }
        let inventoryMessage = InventoryMessage(items: [.init(type: .witnessTransaction, hash: tx.witnessID.hash)])
        await send(.inv, payload: inventoryMessage.data, to: id)
    }

    private func sendBlock(_ block: Block, to id: PeerID, useQueue: Bool = false) async {
        guard state.peers[id] != nil else { return }
        let compactBlockMesssage = CompactBlockMessage(block)
        if useQueue {
            enqueue(.cmpctblock, payload: compactBlockMesssage.data, to: id)
        } else {
            await send(.cmpctblock, payload: compactBlockMesssage.data, to: id)
        }
    }

    /// Request headers from a specific peer.
    private func requestHeaders(_ id: PeerID) async {
        guard state.peers[id] != nil else { return }
        let locatorHashes = await blockchain.blockLocator()
        let getHeaders = GetHeadersMessage(locator: locatorHashes)
        enqueue(.getheaders, payload: getHeaders.data, to: id)
    }

    private func makeVersion(for id: PeerID) async -> VersionMessage {
        guard let peer = state.peers[id] else { preconditionFailure() }

        let lastBlock = await blockchain.height
        return .init(
            protocolVersion: config.version,
            services: config.services,
            receiverServices: peer.version?.services ?? [],
            receiverAddress: peer.version?.senderAddress ?? .any,
            receiverPort: peer.version?.senderPort ?? 0,
            senderAddress: address ?? .any,
            senderPort: port ?? 0,
            nonce: nonce,
            startHeight: lastBlock)
    }

    private func requestNextMissingBlocks(_ id: PeerID) async {
        guard let peer = state.peers[id] else { preconditionFailure() }

        let numberOfBlocksToRequest = config.maxInTransitBlocks - peer.inTransitBlocks.count
        guard numberOfBlocksToRequest > 0 else { return }

        let allInTransitBlocks = state.peers.values.reduce(Set<BlockHash>()) {
            $0.union($1.inTransitBlocks)
        }

        let (blockIDs, updatedLastCommonBlock) = await blockchain.findNextBlocksToDownload(
            bestKnownBlock: peer.bestKnownHeader, lastCommonBlock: peer.lastCommonBlock, count: numberOfBlocksToRequest,
            exclude: allInTransitBlocks.union(processingBlocks))

        state.peers[id]?.lastCommonBlock = updatedLastCommonBlock

        guard !blockIDs.isEmpty else { return }

        state.peers[id]?.inTransitBlocks.formUnion(blockIDs)

        let ibd = await blockchain.isInitialBlockDownload
        let getData = GetDataMessage(
            items: blockIDs.map { .init(type: ibd ? .witnessBlock : .compactBlock, hash: $0.hash) }
        )
        enqueue(.getdata, payload: getData.data, to: id)
    }

    /*
    private func _requestNextMissingBlocks(_ id: PeerID) async {
        guard let peer = state.peers[id] else { preconditionFailure() }

        let numberOfBlocksToRequest = config.maxInTransitBlocks - peer.inTransitBlocks.count
        guard numberOfBlocksToRequest > 0 else { return }

        let allInTransitBlocks = state.peers.values.reduce(Set<BlockHash>()) {
            $0.union($1.inTransitBlocks)
        }

        let blockIDs = await blockchain.nextMissingBlocks(max: numberOfBlocksToRequest, exclude: allInTransitBlocks)

        guard !blockIDs.isEmpty else { return }

        state.peers[id]?.inTransitBlocks.formUnion(blockIDs)

        let ibd = await blockchain.isInitialBlockDownload
        let getData = GetDataMessage(
            items: blockIDs.map { .init(type: ibd ? .witnessBlock : .compactBlock, hash: $0) }
        )
        enqueue(.getdata, payload: getData.data, to: id)
    }
     */

    private func handleBlockUpdate(_ block: Block, status: ValidationStatus) async {
        // The following line causes `findNextBlocksToDownload()` to request the same block twice
        // if status == .merkle { processingBlocks.remove(block.id) }

        if status == .active {
            processingBlocks.remove(block.id)

            let ibd = await blockchain.isInitialBlockDownload
            if !ibd {
                await handleBlockRelay(block)
                // Peers that were told the maximum fee filter rate during initial block download get the real one.
                for id in state.peers.keys where state.peers[id]?.sentFeeFilterRate != nil {
                    await sendFeeFilterIfChanged(to: id)
                }
            }
            // Notify subscribers of new tip
            Task {
                await withDiscardingTaskGroup {
                    for channel in blockChannels {
                        $0.addTask {
                            await channel.send(block)
                        }
                    }
                }
            }
        }
    }

    /// The BIP133 fee filter rate to advertise to peers now.
    ///
    /// As Bitcoin Core's `MaybeSendFeefilter`: during initial block download it's the maximum, since the node
    /// doesn't want transactions yet; afterwards, it's the higher of the mempool's minimum fee rate and the
    /// minimum relay fee rate. Our mempool has no minimum of its own, so that's the minimum relay fee rate.
    private func currentFeeFilterRate() async -> FeeRate {
        if await blockchain.isInitialBlockDownload {
            FeeRate(satoshisPerKilovirtualByte: .maxMoney)
        } else {
            await blockchain.config.minRelayFeeRate
        }
    }

    /// Queues a `feefilter` message for a peer if the rate to advertise differs from the one last sent to it.
    ///
    /// The message is queued rather than sent, as Bitcoin Core sends it on its next pass over the peer's messages.
    ///
    /// - Parameter id: The peer.
    private func sendFeeFilterIfChanged(to id: PeerID) async {
        let feeRate = await currentFeeFilterRate()
        guard let peer = state.peers[id], peer.sentFeeFilterRate != feeRate else { return }
        state.peers[id]?.sentFeeFilterRate = feeRate
        enqueue(.feefilter, payload: FeeFilterMessage(feeRate: feeRate).data, to: id)
    }

    /// Called when the blockchain notifies us that a new block has been found. Relays blocks to peers.
    private func handleBlockRelay(_ block: Block) async {
        await withDiscardingTaskGroup {
            for (id, peer) in state.peers {
                guard !peer.knownBlocks.contains(block.id) else {
                    continue
                }
                $0.addTask {
                    if peer.highBandwidthCompactBlocks {
                        await self.sendBlock(block, to: id)
                    } else {
                        let header = block.header
                        let items = [header]
                        let headersMessage = HeadersMessage(headers: items)
                        if peer.prefersHeaders {
                            await self.send(.headers, payload: headersMessage.data, to: id)
                        } else {
                            let inventoryMessage = InventoryMessage(items: [.init(type: .block, hash: block.id.hash)]
                            )
                            await self.send(.inv, payload: inventoryMessage.data, to: id)
                        }
                    }
                }
            }
        }
    }

    /// Called when the blockchain notifies us that a new transaction has been accepted into the mempool. Relays transactions to peers.
    /// Announces a new mempool transaction to each peer that doesn't know it and whose BIP133 fee filter it passes.
    private func handleTx(_ tx: Transaction) async {
        // A transaction that has left the mempool, mined or replaced, isn't announced, as in Bitcoin Core.
        guard let entry = await blockchain.mempoolEntry(for: tx.id) else { return }
        await withDiscardingTaskGroup {
            for id in state.peers.keys {
                let peer = state.peers[id]!
                guard !peer.knownTxs.contains(tx.id),
                    peer.passesFeeFilter(fee: entry.fee, virtualSize: entry.virtualSize)
                else {
                    continue
                }
                $0.addTask {
                    await self.sendTx(tx, to: id)
                }
            }
        }
    }

    /// Sends a message.
    private func send(_ command: MessageCommand, payload: [UInt8] = [], to id: PeerID) async {
        logger.info("Sending \(command) (\(payload.count)) to \(id)")
        metrics.messagesSent.increment()
        await peerOuts[id]?.send(.init(command, payload: payload, magicBytes: config.network.magicBytes))
    }

    /// Queues a message.
    private func enqueue(_ command: MessageCommand, payload: [UInt8] = [], to id: PeerID) {
        logger.info("Queueing \(command) (\(payload.count)) to \(id)")
        metrics.messagesSent.increment()
        state.peers[id]?.outbox.append(.init(command, payload: payload, magicBytes: config.network.magicBytes))
    }

    /// Processes an incoming version message as part of the handshake.
    private func processVersion(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        guard let peer = state.peers[id], peer.version == nil else {
            // Ignore redundant version message.
            return
        }
        // Inbound connection sequence:
        // <- version (we receive the first message from the connecting peer)
        // -> version
        // -> wtxidrelay
        // -> sendaddrv2
        // <- verack
        // -> verack
        // -> sendcmpct
        // -> ping
        // -> getheaders
        // -> feefilter
        // <- pong

        let ourTime = Date.now

        guard let peerVersion = try? VersionMessage(message.payload) else {
            throw .invalidPayload
        }

        if peerVersion.nonce == nonce {
            throw .connectionToSelf
        }

        if state.peers.values.compactMap(\.version?.nonce).contains(peerVersion.nonce) {
            throw .repeatConnection
        }

        if peerVersion.services.intersection(config.services) != config.services {
            throw .unsupportedServices
        }

        // Inbound connection. Version message is the first message.
        if peerVersion.protocolVersion < config.version {
            throw .unsupportedVersion
        }

        var peerRef = MutableRef(&state.peers[id]!)
        peerRef.value.version = peerVersion
        peerRef.value.reportedHeight = peerVersion.startHeight

        // Warn about peers with skewed clocks, similar to Bitcoin Core's 70 minutes tolerance.
        let timeDiff = Int(ourTime.timeIntervalSince1970) - Int(peerVersion.timestamp.timeIntervalSince1970)
        if abs(timeDiff) > 70 * 60 {
            logger.warning("Peer \(id) clock is offset by \(timeDiff) seconds which exceeds the 70 minutes tolerance.")
        }

        // Outbound connection. Version message is a response to our version.
        if peer.outgoing && peerVersion.protocolVersion > config.version {
            throw .unsupportedVersion
        }

        if peer.incoming {
            let versionMessage = await makeVersion(for: id)
            enqueue(.version, payload: versionMessage.data, to: id)
            enqueue(.wtxidrelay, to: id)
            enqueue(.sendaddrv2, to: id)
        }
    }

    /// BIP339
    private func processWTXIDRelay(from id: PeerID) throws(NodeError) {
        guard let peer = state.peers[id] else { return }

        // Disconnect state.peers that send a WTXIDRELAY message after VERACK.
        if peer.versionAckReceived {
            // Because we disconnect nodes that don't signal for WTXID relay, this code will never be reached.
            throw NodeError.requestedWTXIDRelayAfterVerack
        }

        state.peers[id]!.witnessRelayPreferenceReceived = true

        if peer.v2AddressPreferenceReceived, !peer.versionAckSent {
            state.peers[id]!.versionAckSent = true
            enqueue(.verack, to: id)
        }
    }

    /// BIP155
    private func processSendAddrV2(from id: PeerID) throws(NodeError) {
        guard let peer = state.peers[id] else { return }

        // Disconnect state.peers that send a SENDADDRV2 message after VERACK.
        if peer.versionAckReceived {
            // Because we disconnect nodes that don't ask for v2, this code will never be reached.
            throw NodeError.requestedV2AddrAfterVerack
        }

        state.peers[id]!.v2AddressPreferenceReceived = true

        if peer.witnessRelayPreferenceReceived, !peer.versionAckSent {
            state.peers[id]!.versionAckSent = true
            enqueue(.verack, to: id)
        }
    }

    private func processVerack(from id: PeerID) async throws(NodeError) {
        guard let peer = state.peers[id] else { return }

        if peer.versionAckReceived {
            // Ignore redundant verack.
            return
        }

        // BIP339
        if !peer.witnessRelayPreferenceReceived {
            throw NodeError.missingWTXIDRelayPreference
        }

        // BIP155
        if !peer.v2AddressPreferenceReceived {
            throw NodeError.missingV2AddrPreference
        }

        var sendPong = PongMessage?.none
        var handshakeComplete = false
        {
            var peerRef = MutableRef(&state.peers[id]!)
            peerRef.value.versionAckReceived = true
            peerRef.value.compactBlocksPreferenceSent = true
            if let pong = peerRef.value.pongOnHoldUntilCompactBlocksPreference {
                peerRef.value.pongOnHoldUntilCompactBlocksPreference = nil
                sendPong = pong
            }
            handshakeComplete = peerRef.value.handshakeComplete
            //peerRef = nil
        }()

        // BIP152 send a burst of supported compact block versions followed by a ping to lock it down.
        enqueue(.sendcmpct, payload: SendCompactMessage(highBandwidth: config.highBandwidthCompactBlocks).data, to: id)

        if let sendPong {
            enqueue(.pong, payload: sendPong.data, to: id)
        }
        await sendPingTo(id, useQueue: true)

        if handshakeComplete {
            // Notify subscriber that this connection has become stable
            await withDiscardingTaskGroup { g in
                for channel in connectionChannels {
                    g.addTask {
                        await channel.send(id)
                    }
                }
            }
            logger.info("Handshake successful.")
        }

        await requestHeaders(id)

        await sendFeeFilterIfChanged(to: id)
    }

    private func processPing(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        guard let peer = state.peers[id] else { return }

        guard let ping = try? PingMessage(message.payload) else {
            throw NodeError.invalidPayload
        }

        let pong = PongMessage(nonce: ping.nonce)

        // BIP152 We need to hold the pong until the compact block version was sent.
        if peer.compactBlocksPreferenceSent {
            enqueue(.pong, payload: pong.data, to: id)
        } else {
            state.peers[id]?.pongOnHoldUntilCompactBlocksPreference = pong
        }
    }

    private func processPong(_ message: NetworkMessage, from id: PeerID) throws(NodeError) {
        guard let peer = state.peers[id] else { return }

        guard let pong = try? PongMessage(message.payload) else {
            throw NodeError.invalidPayload
        }

        guard let nonce = peer.lastPingNonce, pong.nonce == nonce else {
            throw NodeError.pingPongMismatch
        }

        state.peers[id]?.lastPingNonce = nil
        state.peers[id]?.checkPongTask?.cancel()

        // BIP152: Lock compact block version on first pong.

        if peer.compactBlocksVersionLocked { return }

        guard let compactBlocksVersion = peer.compactBlocksVersion, compactBlocksVersion >= Self.minCompactBlocksVersion
        else {
            throw NodeError.unsupportedCompactBlocksVersion
        }
        state.peers[id]?.compactBlocksVersionLocked = true
    }

    /// BIP152
    private func processSendCompact(_ message: NetworkMessage, from id: PeerID) throws(NodeError) {
        guard let peer = state.peers[id] else { return }

        guard let sendCompact = try? SendCompactMessage(message.payload) else {
            throw NodeError.invalidPayload
        }

        // We let the negotiation play out for versions lower than our max supported. When version is finally locked we will enforce our minimum supported version as well.
        if peer.compactBlocksVersion == nil, sendCompact.version <= Self.maxCompactBlocksVersion {
            state.peers[id]?.highBandwidthCompactBlocks = sendCompact.highBandwidth
            state.peers[id]?.compactBlocksVersion = sendCompact.version
        }
    }

    /// BIP133
    private func processFeeFilter(_ message: NetworkMessage, from id: PeerID) throws(NodeError) {
        guard let feeFilter = try? FeeFilterMessage(message.payload) else {
            logger.error("Could not parse fee filter message")
            throw NodeError.invalidPayload
        }

        state.peers[id]?.feeFilterRate = feeFilter.feeRate
    }

    private func processGetHeaders(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        guard state.peers[id] != nil else { return }

        guard let getHeaders = try? GetHeadersMessage(message.payload) else {
            logger.error("Could not parse get headers message")
            throw NodeError.invalidPayload
        }

        logger.info("getheaders: \(getHeaders.locator.first?.displayHex ?? "-")")
        let headers = await blockchain.headers(matching: getHeaders.locator)
        let headersMessage = HeadersMessage(headers: headers)
        enqueue(.headers, payload: headersMessage.data, to: id)
    }

    private func processHeaders(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        guard state.peers[id] != nil else { return }

        guard let headersMessage = try? HeadersMessage(message.payload) else {
            throw NodeError.invalidPayload
        }

        state.peers[id]!.registerKnownBlocks(headersMessage.headers.map(\.id))

        let headerProcessingResult: MultipleHeadersProcessingResult
        do {
            headerProcessingResult = try await blockchain.processHeaders(headersMessage.headers)
        } catch {
            logger.error("Issue processing headers from peer \(id):\n\(error)")
            // state.peers[id]?.height = await blockchain.height
            return
        }
        updatePeer(id, with: headerProcessingResult)

        // If we are close to the tip (24 hours) we allow parallel
        if await blockchain.hasRecentHeader {
            headersSyncPeerID = nil
        } else if headersSyncPeerID == nil {
            headersSyncPeerID = id
        }

        if headersMessage.headers.count == HeadersMessage.maxCount {
            guard headersSyncPeerID == nil || headersSyncPeerID == id else {
                return
            }
            await requestHeaders(id)
        } else {
            let headers = await blockchain.headerHeight // Just the total
            logger.info("All headers downloaded from peer \(id): \(headers).")

            // BIP130 delaying `sendheaders` until we don't need more headers. Do this for this particular peer.
            enqueue(.sendheaders, to: id)
            state.peers[id]!.allHeadersDownloaded = true

            var doneSyncingHeaders = true
            for peerID in state.peers.keys {
                guard peerID != id, !state.peers[peerID]!.allHeadersDownloaded else {
                    continue
                }
                doneSyncingHeaders = false
                await requestHeaders(peerID)
                break
            }
            if doneSyncingHeaders {
                logger.info("All headers downloaded from all peers.")
                await requestNextMissingBlocks(id)
            }
        }
    }

    private func updatePeer(_ id: PeerID, with headerProcessingResult: SingleHeaderProcessingResult) {
        var headerRefs = Set<BlockRef>()
        if let (headerRef, _) = headerProcessingResult.headerAndPrevious {
            headerRefs.insert(headerRef)
        }
        updatePeer(
            id,
            with: .init(
                headerRefs: headerRefs, connectedHeaders: headerProcessingResult.connectedHeaders,
                heldHeaders: headerProcessingResult.heldHeaders))
    }

    private func updatePeer(_ id: PeerID, with headerProcessingResult: MultipleHeadersProcessingResult) {
        // Update peer's held headers (non-connecting)
        state.peers[id]!.heldHeaders.formUnion(headerProcessingResult.heldHeaders)

        // Update bestKnownHeader for peer
        let maxChainworkRef = headerProcessingResult.headerRefs.max(by: { $0.chainwork < $1.chainwork })

        if let maxChainworkRef {
            if let bestKnownHeader = state.peers[id]!.bestKnownHeader {
                if maxChainworkRef.chainwork > bestKnownHeader.chainwork {
                    state.peers[id]!.bestKnownHeader = maxChainworkRef
                }
            } else {
                state.peers[id]!.bestKnownHeader = maxChainworkRef
            }
        }

        // Remove connected headers from peers' held list and update best known header for each peer
        for connectedHeader in headerProcessingResult.connectedHeaders {
            let connectedHeaderID = connectedHeader.header.id
            for (peerID, peer) in state.peers {
                if !peer.heldHeaders.contains(connectedHeaderID) {
                    continue
                }
                state.peers[peerID]!.heldHeaders.remove(connectedHeaderID)
                if let bestKnownHeader = peer.bestKnownHeader {
                    if connectedHeader.chainwork > bestKnownHeader.chainwork {
                        state.peers[id]!.bestKnownHeader = connectedHeader
                    }
                } else {
                    state.peers[id]!.bestKnownHeader = connectedHeader
                }
            }
        }
    }

    private func processSendHeaders(from id: PeerID) async throws(NodeError) {
        guard state.peers[id] != nil else { return }
        state.peers[id]!.prefersHeaders = true
    }

    private func processBlock(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        guard state.peers[id] != nil else { return }

        guard let block = try? Block(message.payload) else {
            throw NodeError.invalidPayload
        }

        logger.debug("Received block \(block.id.displayHex)")

        state.peers[id]!.registerKnownBlocks([block.id])
        let removed = state.peers[id]?.inTransitBlocks.remove(block.id)

        processingBlocks.insert(block.id)
        let headerProcessingResult: SingleHeaderProcessingResult
        do {
            headerProcessingResult = try await blockchain.processBlock(
                block, isRequested: removed != nil, immediate: false)
        } catch {
            processingBlocks.remove(block.id)
            throw .blockchain(error)
        }

        updatePeer(id, with: headerProcessingResult)

        // TODO-003: Remove dead single-peer block download code
        /*
         // Code for only requesting blocks from the same peer
        if state.peers[id]!.inTransitBlocks == 0 {
            await requestNextMissingBlocks(id)
        }
         */

        // Code for requesting blocks from multiple peers
        let currentChainwork = await blockchain.chainwork
        var lowestInTransitBlocks = config.maxInTransitBlocks
        var selectedPeerID = PeerID?.none
        // Looking for the peer which has the least amount of in transit blocks
        for (id, peer) in state.peers {
            let inTransitBlocks = peer.inTransitBlocks.count

            guard let bestKnownHeader = peer.bestKnownHeader, bestKnownHeader.chainwork > currentChainwork else {
                continue
            }
            // TODO-004: Limit block requests to peers with nothing in transit (#530, #531)
            if inTransitBlocks < lowestInTransitBlocks, inTransitBlocks == 0 {
                lowestInTransitBlocks = inTransitBlocks
                selectedPeerID = id
            }
        }
        if let selectedPeerID {
            await requestNextMissingBlocks(selectedPeerID)
        } else {
            logger.debug("All peers have reached their maximum in transit blocks")
        }
    }

    private func processGetData(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        guard state.peers[id] != nil else { return }

        guard let getDataMessage = try? GetDataMessage(message.payload) else {
            throw NodeError.invalidPayload
        }

        if await blockchain.isInitialBlockDownload {
            return
        }

        let compactBlockHashes = getDataMessage.items.filter { $0.type == .compactBlock }.map { BlockHash($0.hash) }
        if !compactBlockHashes.isEmpty {
            let blocks = await blockchain.blocks(matching: compactBlockHashes)
            for block in blocks {
                await sendBlock(block, to: id, useQueue: true)
            }
        }

        let blockHashes = getDataMessage.items.filter { $0.type == .witnessBlock }.map { BlockHash($0.hash) }
        if !blockHashes.isEmpty {
            let blocks = await blockchain.blocks(matching: blockHashes)

            for block in blocks {
                enqueue(.block, payload: block.data, to: id)
            }
        }

        let txHashes = getDataMessage.items.filter { $0.type == .witnessTransaction }.map {
            TransactionIdentifier($0.hash)
        }
        if !txHashes.isEmpty {
            let txs = await blockchain.transactions(matching: txHashes)
            for tx in txs {
                enqueue(.tx, payload: tx.data, to: id)
            }
        }
    }

    private func processInventory(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        guard state.peers[id] != nil else { return }

        guard let inventoryMessage = try? InventoryMessage(message.payload) else {
            throw NodeError.invalidPayload
        }

        var blockIDs = [BlockHash]()
        var txIDs = [TransactionIdentifier]()
        for item in inventoryMessage.items {
            switch item.type {
            case .witnessBlock, .block:
                blockIDs.append(BlockHash(item.hash))
            case .witnessTransaction, .transaction, .legacyWitnessTransaction:
                txIDs.append(TransactionIdentifier(item.hash))
            default:
                preconditionFailure("Received unknown inventory type \(item.type)")
            }
        }
        var items = [InventoryItem]()
        if await !blockchain.isInitialBlockDownload {
            for txID in await blockchain.missingTransactions(matching: txIDs) {
                items.append(.init(type: .witnessTransaction, hash: txID.hash))
            }
        }
        for blockID in await blockchain.missingBlocks(matching: blockIDs) {
            items.append(.init(type: .witnessBlock, hash: blockID.hash))
        }
        guard !items.isEmpty else { return }
        let getData = GetDataMessage(items: items)
        enqueue(.getdata, payload: getData.data, to: id)
    }

    private func processTx(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        guard state.peers[id] != nil else { return }

        let tx: Transaction
        do {
            tx = try Transaction(message.payload)
        } catch {
            throw NodeError.invalidPayload
        }
        if await blockchain.isInitialBlockDownload {
            return
        }
        state.peers[id]!.registerKnownTxs([tx.id])
        do {
            try await blockchain.addTransaction(tx)
        } catch {
            logger.warning("tx rejected by mempool: \(tx.id.displayHex)")
        }
    }

    private func processCompactBlock(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        guard state.peers[id] != nil else { return }

        guard let compactBlockMessage = try? CompactBlockMessage(message.payload) else {
            throw NodeError.invalidPayload
        }

        let header = compactBlockMessage.header
        state.peers[id]!.registerKnownBlocks([header.id])

        let txCount = compactBlockMessage.shortIDs.count + compactBlockMessage.prefilledTransactions.count
        // The indices ascend, so the last must be in the block for all of them to be.
        guard compactBlockMessage.prefilledTransactions.last.map({ $0.index < txCount }) ?? true else {
            throw NodeError.invalidPayload
        }
        var txs: [Transaction?] = .init(repeating: nil, count: txCount)

        for prefilled in compactBlockMessage.prefilledTransactions {
            txs[prefilled.index] = prefilled.transaction
        }

        let mempoolTxs = await blockchain.mempoolTransactions(
            shortIDs: compactBlockMessage.shortIDs, header: compactBlockMessage.header, nonce: compactBlockMessage.nonce
        )

        var j = 0
        for i in txs.indices {
            if txs[i] == nil {
                if mempoolTxs[j] != nil {
                    txs[i] = mempoolTxs[j]
                }
                j += 1
            }
        }

        let missingTxIndices = txs.enumerated().compactMap { i, tx in
            if tx == nil { i } else { nil }
        }

        let headerProcessingResult: SingleHeaderProcessingResult
        if missingTxIndices.isEmpty {
            var block = compactBlockMessage.header
            block.txs = txs.compactMap { $0 }
            precondition(block.txs.count == txs.count)

            // TODO-005: Make handshake sends non-blocking
            do {
                headerProcessingResult = try await blockchain.processBlock(block, isRequested: true, immediate: true)
            } catch {
                throw .blockchain(error)
            }
        } else {
            do {
                headerProcessingResult = try await blockchain.processHeader(header)
            } catch {
                throw .blockchain(error)
            }

            pendingBlockTxs[header.id] = txs
            let getBlockTxs = GetBlockTransactionsMessage(
                blockHash: compactBlockMessage.header.id, indices: missingTxIndices)
            enqueue(.getblocktxn, payload: getBlockTxs.data, to: id)
        }
        updatePeer(id, with: headerProcessingResult)
    }

    private func processGetBlockTxs(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        guard state.peers[id] != nil else { return }
        guard let getBlockTxsMessage = try? GetBlockTransactionsMessage(message.payload) else {
            throw .invalidPayload
        }
        guard let block = await blockchain.block(for: getBlockTxsMessage.blockHash) else {
            throw .blockNotFound
        }
        // The indices ascend, so the last must be in the block for all of them to be.
        guard getBlockTxsMessage.indices.last.map(block.txs.indices.contains) ?? true else {
            throw .invalidPayload
        }
        let txs = getBlockTxsMessage.indices.map { block.txs[$0] }
        let blockTxs = BlockTransactionsMessage(blockHash: block.id, transactions: txs)
        enqueue(.blocktxn, payload: blockTxs.data, to: id)
    }

    private func processBlockTxs(_ message: NetworkMessage, from id: PeerID) async throws(NodeError) {
        guard state.peers[id] != nil else { return }

        guard let blockTxsMessage = try? BlockTransactionsMessage(message.payload) else {
            throw .invalidPayload
        }

        guard var pendingBlockTxs = pendingBlockTxs[blockTxsMessage.blockHash] else { return }
        self.pendingBlockTxs[blockTxsMessage.blockHash] = nil

        guard blockTxsMessage.transactions.count == pendingBlockTxs.count(where: { $0 == nil }) else {
            throw .invalidPayload
        }
        var j = 0
        for i in pendingBlockTxs.indices {
            if pendingBlockTxs[i] == nil {
                pendingBlockTxs[i] = blockTxsMessage.transactions[j]
                j += 1
            }
        }

        guard var block = await blockchain.header(for: blockTxsMessage.blockHash) else {
            throw .blockNotFound
        }
        block.txs = pendingBlockTxs.compactMap { $0 }
        let headerProcessingResult: SingleHeaderProcessingResult
        do {
            // TODO-005: Make handshake sends non-blocking
            headerProcessingResult = try await blockchain.processBlock(block, isRequested: true, immediate: true)
        } catch {
            throw .blockchain(error)
        }
        updatePeer(id, with: headerProcessingResult)
    }

    static let minCompactBlocksVersion = 2
    static let maxCompactBlocksVersion = 2
}
