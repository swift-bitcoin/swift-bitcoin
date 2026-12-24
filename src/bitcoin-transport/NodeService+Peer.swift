public import struct BitcoinBase.FeeRate

extension NodeService {
    /// What a ``NodeService`` knows about one of its peers, at one moment.
    public struct Peer: Sendable, Identifiable {
        init(id: PeerID, _ state: PeerState) {
            self.id = id
            host = state.host
            port = state.port
            isIncoming = state.incoming
            version = state.version
            isHandshakeComplete = state.handshakeComplete
            reportedHeight = state.reportedHeight
            feeFilterRate = state.feeFilterRate
        }

        /// The peer's identifier, as ``NodeService/addPeer(host:port:incoming:)`` returned it.
        public let id: PeerID

        /// The peer's host, as given to ``NodeService/addPeer(host:port:incoming:)``.
        public let host: String

        /// The peer's port, as given to ``NodeService/addPeer(host:port:incoming:)``.
        public let port: Int

        /// Whether the peer started the connection.
        public let isIncoming: Bool

        /// The `version` message the peer sent, once it has: its protocol version, services and user agent.
        public let version: VersionMessage?

        /// Whether both sides have sent and acknowledged their `version`, so the connection is ready.
        public let isHandshakeComplete: Bool

        /// The height of the peer's best chain, as it last told the node.
        public let reportedHeight: Int

        /// The lowest fee rate of transactions the peer wants announced ([BIP133]), if it said.
        ///
        /// [BIP133]: https://github.com/bitcoin/bips/blob/master/bip-0133.mediawiki
        public let feeFilterRate: FeeRate?
    }
}
