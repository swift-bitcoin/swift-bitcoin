package struct ReindexStatusRPC: RPCCommand, Sendable {
    package typealias Params = Never
    package typealias Result = Bool

    package init() {}

    package static let method = "reindex-status"
    package static let params = ""
    package static let description: String = "Returns whether there is currently a re-indexation process taking place."
}
