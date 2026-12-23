import BitcoinBase

package import class BitcoinBlockchain.BlockchainService
package import struct JSONRPC.GetBlockHashRPC
package import struct JSONRPC.JSONRPCResponse

extension GetBlockHashRPC {
    package func run(blockchain: BlockchainService) async throws(JSONRPCResponse.Error) -> Result {
        guard let blockID = await blockchain.blockID(at: params.height) else {
            throw .init(.invalidParams, "Block not found at height \(params.height).")
        }

        let result = blockID.displayHex
        return .init(hash: result)
    }
}
