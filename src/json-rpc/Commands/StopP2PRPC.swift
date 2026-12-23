/// Stops listening to incoming peer-to-peer connections.
package struct StopP2PRPC: RPCCommand, Sendable {
    package typealias Params = Never
    package typealias Result = Never

    package static let method = "stop-p2p"
    package static let params = ""
    package static let description = "Stops listening to incoming peer-to-peer connections."
}
