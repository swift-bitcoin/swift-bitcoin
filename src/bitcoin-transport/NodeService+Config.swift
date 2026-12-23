extension NodeService {
    /// How a ``NodeService`` takes part in the network.
    public struct Config: Sendable {
        /// Creates a node configuration.
        ///
        /// - Parameters:
        ///   - network: The network the node is part of.
        ///   - version: The protocol version the node speaks.
        ///   - services: The services the node offers, and requires of its peers.
        ///   - maxInTransitBlocks: The most blocks the node asks a peer for at once.
        ///   - highBandwidthCompactBlocks: Whether the node asks peers to send new blocks as compact blocks without
        ///     announcing them first ([BIP152]).
        ///   - keepAliveFrequency: How long, in seconds, a connection can stay quiet before the node pings the peer,
        ///     or `nil` to never ping.
        ///   - pongTolerance: How long, in seconds, the node waits for a pong before it disconnects the peer.
        ///
        /// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
        public init(
            network: NodeNetwork = .regtest, version: ProtocolVersion = .latest,
            services: ProtocolServices = [.network, .witness], maxInTransitBlocks: Int = 16,
            highBandwidthCompactBlocks: Bool = false, keepAliveFrequency: Int? = 2 * 60, pongTolerance: Int = 20 * 60
        ) {
            self.network = network
            self.version = version
            self.services = services
            self.maxInTransitBlocks = maxInTransitBlocks
            self.highBandwidthCompactBlocks = highBandwidthCompactBlocks
            self.keepAliveFrequency = keepAliveFrequency
            self.pongTolerance = pongTolerance
        }

        /// The network the node is part of.
        public let network: NodeNetwork

        /// The protocol version the node speaks.
        public let version: ProtocolVersion

        /// The services the node offers, and requires of its peers.
        public let services: ProtocolServices

        /// The most blocks the node asks a peer for at once.
        public let maxInTransitBlocks: Int

        /// Whether the node asks peers to send new blocks as compact blocks without announcing them first ([BIP152]).
        ///
        /// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
        public let highBandwidthCompactBlocks: Bool

        /// How long, in seconds, a connection can stay quiet before the node pings the peer, or `nil` to never ping.
        public let keepAliveFrequency: Int?

        /// How long, in seconds, the node waits for a pong before it disconnects the peer.
        public let pongTolerance: Int
    }
}
