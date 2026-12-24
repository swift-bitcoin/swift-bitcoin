/// Disconnects peer from node. Returns true if successful.
package struct DisconnectPeerRPC: RPCCommand, Sendable {
    package struct Params: Codable, Sendable {
        package init(peerID: Int /* PeerID */) {
            self.peerID = peerID
        }

        package let peerID: Int /* PeerID */
    }

    package typealias Result = Bool

    package init(_ params: Params) {
        self.params = params
    }

    package let params: Params

    package static let method = "disconnect-peer"
    package static let params = "<peer-id>"
    package static let description = "Disconnects peer from node. Returns true if successful."
}
