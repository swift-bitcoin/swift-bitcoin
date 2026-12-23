/// Connects to a peer. Returns the new peer's ID if successful.

import Foundation

package struct ConnectRPC: RPCCommand, Sendable {
    package struct Params: Codable, Sendable {
        package init(host: String, port: Int?) {
            self.host = host
            self.port = port
        }

        package let host: String
        package let port: Int?
    }

    package typealias Result = Int // PeerID

    package static let method = "connect"
    package static let params = "<host> [<port>]"
    package static let description = "Connects to a peer. Returns the new peer's ID if successful."
}
