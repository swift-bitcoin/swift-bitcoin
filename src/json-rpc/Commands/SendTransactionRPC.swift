/// Submits a new (raw) transaction to the mempool. The transaction needs to be both valid and signed for it to be accepted.
package struct SendTransactionRPC: RPCCommand, Sendable {
    package struct Params: Codable, Sendable {
        package init(transactionData: String) {
            self.transactionData = transactionData
        }

        package let transactionData: String
    }

    package struct Result: Codable, Sendable {
        package init(mempoolSize: Int) {
            self.mempoolSize = mempoolSize
        }

        package let mempoolSize: Int
    }

    package init(_ params: Params) {
        self.params = params
    }

    package let params: Params

    package static let method = "send-transaction"
    package static let params = "<raw-transaction>"
    package static let description = "Submits the specified transaction to the node."
}
