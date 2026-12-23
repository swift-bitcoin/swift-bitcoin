/// Return information about all known tips in the block tree, including the main chain as well as orphaned branches.
package struct GetChainTipsRPC: RPCCommand, Sendable {
    package typealias Params = Never

    package typealias Result = [Tip]

    package struct Tip: Codable, Sendable {
        package init(height: Int, hash: String, branchlen: Int, status: GetChainTipsRPC.Tip.Status) {
            self.height = height
            self.hash = hash
            self.branchlen = branchlen
            self.status = status
        }

        package enum Status: String, Codable, Sendable {
            /// This branch contains at least one invalid block
            case invalid

            /// Not all blocks for this branch are available, but the headers are valid
            case headersOnly = "headers-only"

            /// All blocks are available for this branch, but they were never fully validated
            case validHeaders = "valid-headers"

            /// This branch is not part of the active chain, but is fully validated
            case validFork = "valid-fork"

            /// This is the tip of the active main chain, which is certainly valid
            case active
        }

        /// height of the chain tip
        package let height: Int

        /// block hash of the tip
        package let hash: String

        /// zero for main chain, otherwise length of branch connecting the tip to the main chain
        package let branchlen: Int

        /// status of the chain, "active" for the main chain
        package let status: Status
    }

    package init() {}

    package static let method = "get-chain-tips"
    package static let params = ""
    package static let description: String =
        "Return information about all known tips in the block tree, including the main chain as well as orphaned branches."
}
