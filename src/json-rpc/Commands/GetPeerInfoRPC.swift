/// Returns a list of peers along with information about them.
package struct GetPeerInfoRPC: RPCCommand, Sendable {
    package typealias Params = Never

    package typealias Result = [ResultItem]

    package struct ResultItem: Codable, Sendable {
        package enum ConnectiontType: Codable, Sendable { case outgoing, incoming }

        package init(id: Int, connectionType: ConnectiontType) {
            self.id = id
            self.connectionType = connectionType
        }

        package let id: Int
        package let connectionType: ConnectiontType
    }

    package init() {}

    package static let method = "get-peer-info"
    package static let params = ""
    package static let description = "Returns a list of peers along with information about them."
}
