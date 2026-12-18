public import typealias BitcoinBase.Amount

public struct NodeState: Sendable {
    public init(feeFilterRate: Amount = 1, peers: [PeerID: PeerState] = [:]) {
        self.feeFilterRate = feeFilterRate
        self.peers = peers
    }

    /// BIP133: Our current fee filter rate for transactions relayed to us by state.state.peers. Default: 1 satoshi per virtual byte (sat/vbyte).
    public var feeFilterRate: Amount // TODO-013: Allow fee filter rate to be set via RPC (#189)

    /// Peer information.
    public internal(set) var peers = [PeerID: PeerState]()

    @usableFromInline static let initial = Self()
}
