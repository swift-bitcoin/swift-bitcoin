/// The mutable state of a ``NodeService``: what it knows about its peers.
package struct NodeState: Sendable {
    /// Creates a node state with the given peers.
    package init(peers: [PeerID: PeerState] = [:]) {
        self.peers = peers
    }

    /// Peer information.
    package internal(set) var peers = [PeerID: PeerState]()

    static let initial = Self()
}
