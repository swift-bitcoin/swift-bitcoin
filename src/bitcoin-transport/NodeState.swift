public import struct BitcoinBase.FeeRate

public struct NodeState: Sendable {
    public init(
        feeFilterRate: FeeRate = .init(satoshisPerKilovirtualByte: 1), peers: [PeerID: PeerState] = [:]
    ) {
        self.feeFilterRate = feeFilterRate
        self.peers = peers
    }

    /// BIP133: Our current fee filter rate for transactions relayed to us by peers.
    ///
    /// Default: 1 sat/kvB, that is 0.001 sat/vB, which filters out almost nothing.
    public var feeFilterRate: FeeRate // TODO-013: Allow fee filter rate to be set via RPC (#189)

    /// Peer information.
    public internal(set) var peers = [PeerID: PeerState]()

    @usableFromInline static let initial = Self()
}
