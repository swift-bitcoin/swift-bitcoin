public import BitcoinBlockchain // Transaction.defaultMinRelayFee

public import struct BitcoinBase.FeeRate
public import struct BitcoinBase.Transaction

public struct NodeParams: Sendable {
    public init(
        network: NodeNetwork = .regtest, version: ProtocolVersion = .latest, services: ProtocolServices = .all,
        maxInTransitBlocks: Int = 16, minRelayFeeRate: FeeRate = Transaction.defaultMinRelayFee,
        highBandwidthCompactBlocks: Bool = false,
        keepAliveFrequency: Int? = 2 * 60, pongTolerance: Int = 20 * 60
    ) {
        self.network = network
        self.version = version
        self.services = services
        self.maxInTransitBlocks = maxInTransitBlocks
        self.minRelayFeeRate = minRelayFeeRate
        self.highBandwidthCompactBlocks = highBandwidthCompactBlocks
        self.keepAliveFrequency = keepAliveFrequency
        self.pongTolerance = pongTolerance
    }

    /// The type of bitcoin network this node is part of.
    public let network: NodeNetwork

    public let version: ProtocolVersion
    public let services: ProtocolServices

    public let maxInTransitBlocks: Int
    /// The lowest fee rate of transactions the node relays (Bitcoin Core's `-minrelaytxfee`).
    ///
    /// The node advertises it to each peer in a BIP133 `feefilter` message, so peers don't announce transactions that
    /// pay less. Defaults to `Transaction.defaultMinRelayFee`, 100 sat/kvB, as in Bitcoin Core.
    public let minRelayFeeRate: FeeRate
    public let highBandwidthCompactBlocks: Bool

    /// Optional frequency to send keep-alive ping to peers in seconds. Default value is `60`. Nil value means regular pings will not be sent.
    public let keepAliveFrequency: Int?

    /// How long (in seconds) will the node wait for the pong response from peer which has been sent a ping.  Default value is `15`.
    public let pongTolerance: Int
}
