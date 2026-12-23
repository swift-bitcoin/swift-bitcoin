/// Summary of current mempool information including a list of transaction IDs.
package struct GetMempoolRPC: RPCCommand, Sendable {
    package typealias Params = Never

    package struct Result: Codable, Sendable {
        package init(size: Int, txs: [String]) {
            self.size = size
            self.txs = txs
        }

        let size: Int
        let txs: [String]
    }

    package init() {}

    package static let method = "get-mempool"
    package static let params = ""
    package static let description: String =
        "Summary of current mempool information including a list of transaction IDs."
}
