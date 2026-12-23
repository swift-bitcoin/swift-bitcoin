/// Block hash by height.
package struct GetBlockHashRPC: RPCCommand, Sendable {
    package struct Params: Codable, Sendable {
        package init(height: Int) {
            self.height = height
        }

        package let height: Int
    }

    package struct Result: Codable, Sendable {
        package init(hash: String) {
            self.hash = hash
        }

        package let hash: String
    }

    package init(_ params: Params) {
        self.params = params
    }

    package let params: Params

    package static let method = "get-block-hash"
    package static let params = "<height>"
    package static let description = "Returns hash of block in best-block-chain at height provided."
}
