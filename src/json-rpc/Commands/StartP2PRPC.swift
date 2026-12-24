/// Starts listening to peer-to-peer connections.
package struct StartP2PRPC: RPCCommand, Sendable {
    package struct Params: Codable, Sendable {
        package init(host: String, port: Int) {
            self.host = host
            self.port = port
        }

        package let host: String
        package let port: Int
    }

    package typealias Result = Bool

    package static let method = "start-p2p"
    package static let params = "<remote-address> <remote-port>"
    package static let description = "Starts listening to peer-to-peer connections."
}
