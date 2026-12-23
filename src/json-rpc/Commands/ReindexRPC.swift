package struct ReindexRPC: RPCCommand, Sendable {
    package typealias Params = Never
    package typealias Result = Never

    package init() {}

    package static let method = "reindex"
    package static let params = ""
    package static let description = "Recreates the block index, chain state (coins) and block undo data files."
}
