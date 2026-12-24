/// Transaction information including ID, witness ID, inputs and outputs. For each output a raw value is also included in order to facilitate the signing of transactions which require the serialization of previous outputs.
package struct GetTransactionRPC: RPCCommand, Sendable {
    package struct Params: Codable, Sendable {
        package init(transactionID: String) {
            self.transactionID = transactionID
        }

        package let transactionID: String // A transaction identifier.
    }

    package struct Result: Codable, Sendable {
        package init(
            id: String, witnessID: String, inputs: [GetTransactionRPC.Result.Input],
            outputs: [GetTransactionRPC.Result.Output]
        ) {
            self.id = id
            self.witnessID = witnessID
            self.inputs = inputs
            self.outputs = outputs
        }

        package struct Input: Codable, Sendable {
            package init(tx: String, output: Int) {
                self.tx = tx
                self.output = output
            }

            package let tx: String
            package let output: Int
        }

        package struct Output: Codable, Sendable {
            package init(raw: String, amount: Int, script: String) {
                self.raw = raw
                self.amount = amount
                self.script = script
            }

            package let raw: String
            package let amount: Int
            package let script: String
        }

        package let id: String
        package let witnessID: String
        package let inputs: [Input]
        package let outputs: [Output]
    }

    package init(_ params: Params) {
        self.params = params
    }

    package let params: Params

    package static let method = "get-transaction"
    package static let params = "<transaction-id>"
    package static let description = "Returns transaction data for the specified transaction ID."
}
