/// Displays status for all of the node's services.
package struct StatusRPC: RPCCommand, Sendable {
    package typealias Params = Never

    package struct Result: Codable, Sendable {
        package struct RPCService: Codable, Sendable {
            package init(listening: Bool, host: String, port: Int, overallConnections: Int, activeConnections: Int) {
                self.listening = listening
                self.host = host
                self.port = port
                self.overallConnections = overallConnections
                self.activeConnections = activeConnections
            }

            let listening: Bool
            let host: String?
            let port: Int?
            let overallConnections: Int
            let activeConnections: Int
        }

        package struct P2PService: Codable, Sendable {
            package init(
                listening: Bool, host: String?, port: Int?, overallConnections: Int, sessionConnections: Int,
                activeConnections: Int
            ) {
                self.listening = listening
                self.host = host
                self.port = port
                self.overallConnections = overallConnections
                self.sessionConnections = sessionConnections
                self.activeConnections = activeConnections
            }

            let listening: Bool
            let host: String?
            let port: Int?
            let overallConnections: Int
            let sessionConnections: Int
            let activeConnections: Int
        }

        package struct P2PClient: Codable, Sendable {
            package init(
                peerID: Int /* PeerID */, connected: Bool, remoteHost: String, remotePort: Int, localPort: Int?
            ) {
                self.peerID = peerID
                self.connected = connected
                self.remoteHost = remoteHost
                self.remotePort = remotePort
                self.localPort = localPort
            }

            package let peerID: Int /* PeerID */
            let connected: Bool
            let remoteHost: String
            let remotePort: Int
            let localPort: Int?
        }

        package init(
            rpcStatus: StatusRPC.Result.RPCService, p2pStatus: StatusRPC.Result.P2PService,
            p2pClientStatus: [StatusRPC.Result.P2PClient]
        ) {
            self.rpcStatus = rpcStatus
            self.p2pStatus = p2pStatus
            self.p2pClientStatus = p2pClientStatus
        }

        let rpcStatus: RPCService
        let p2pStatus: P2PService
        let p2pClientStatus: [P2PClient]
    }

    package init() {}

    package static let method = "status"
    package static let params = ""
    package static let description = "Displays status for all of the node's services."
}
