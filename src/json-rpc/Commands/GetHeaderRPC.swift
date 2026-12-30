/// Get information about the block header.
package struct GetHeaderRPC: RPCCommand, Sendable {
    package struct Params: Codable, Sendable {
        package init(blockID: String) {
            self.blockID = blockID
        }

        package let blockID: String // A block identifier.
    }

    package struct Result: Codable, Sendable {
        package init(
            id: String, confirmations: Int, status: String, height: Int, version: Int, versionHex: String,
            merkleRoot: String, time: Int, medianTime: Int, nonce: UInt32, bits: String, difficulty: Double,
            chainwork: String, previous: String, nextBlock: String?
        ) {
            self.id = id
            self.confirmations = confirmations
            self.status = status
            self.height = height
            self.version = version
            self.versionHex = versionHex
            self.merkleRoot = merkleRoot
            self.time = time
            self.medianTime = medianTime
            self.nonce = nonce
            self.bits = bits
            self.difficulty = difficulty
            self.chainwork = chainwork
            self.previous = previous
            self.nextBlock = nextBlock
        }

        /// Block ID or _hash_ e.g. `1205ad9b86df6d01c2fbdaef1cc08dcbd02ec3b875763c978da44d87f55fedc2`
        package let id: String

        /// How many mined blocks on top of this one or `chain.totalBlocks - block.height`. Always 1 or higher.
        package let confirmations: Int

        package let status: String

        /// The height of this block (0-based index).
        package let height: Int

        package let version: Int // "version": 536870912,
        package let versionHex: String // "versionHex": "20000000",

        // "merkleroot": "cda84ffb2707461958ad15d50387a167d31c0fd77205496b0761230e460c4ccc",
        package let merkleRoot: String
        package let time: Int // "time": 1740763178,
        package let medianTime: Int // "mediantime": 1740763178,
        package let nonce: UInt32 // "nonce": 4,
        package let bits: String // "bits": "207fffff",
        package let difficulty: Double // "difficulty": 4.656542373906925e-10,
        package let chainwork: String // "chainwork": "0000000000000000000000000000000000000000000000000000000000000004",

        // "previousblockhash": "0f9188f13cb7b2c71f2a335e3a4fc328bf5beb436012afca590b1a11466e2206",
        package let previous: String

        // "nextblockhash": "3dc83cd173be15191c8f1bdbf5ac00a28a8c53f5ac40a912a4c9612378a1f258",
        package let nextBlock: String?
    }

    package init(_ params: Params) {
        self.params = params
    }

    package let params: Params

    package static let method = "get-header"
    package static let params = "<block-id>"
    package static let description = "Returns information about the specified block header."
}
