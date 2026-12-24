package struct ReindexStopRPC: RPCCommand, Sendable {
    package typealias Params = Never
    package typealias Result = Never

    package init() {}

    package static let method = "reindex-stop"
    package static let params = ""
    package static let description = "Interrupts the running re-indexation process."
}
