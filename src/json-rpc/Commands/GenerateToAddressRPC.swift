/// Mine to a specified address and return the block hashes.
package struct GenerateToAddressRPC: RPCCommand, Sendable {
    package struct Params: Codable, Sendable {
        package init(blocks: Int, address: String, maxTries: Int? = nil) {
            self.blocks = blocks
            self.address = address
            self.maxTries = maxTries
        }

        package let blocks: Int
        package let address: String
        package let maxTries: Int?
    }

    package typealias Result = [String]

    package init(_ params: Params) {
        self.params = params
    }

    package let params: Params

    package static let method = "generate-to-address"
    package static let params = "<blocks> <address> [maxTries]"
    package static let description = "Mine to a specified address and return the block hashes."
}
