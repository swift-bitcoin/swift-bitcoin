/// The mutable state of a ``NodeService``: what it knows about its peers.
public struct NodeState: Sendable {
    /// Creates a node state with the given peers.
    public init(peers: [PeerID: PeerState] = [:]) {
        self.peers = peers
    }

    /// Peer information.
    public internal(set) var peers = [PeerID: PeerState]()

    @usableFromInline static let initial = Self()
}
