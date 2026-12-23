package struct StopRPC: RPCCommand, Sendable {
    package typealias Params = Never
    package typealias Result = Never

    package static let method = "stop"
    package static let params = ""
    package static let description = "Stops all services."
}
