import BitcoinBase

package import class BitcoinBlockchain.BlockchainService
package import struct JSONRPC.GetMempoolRPC

extension GetMempoolRPC {
    package func run(blockchain: BlockchainService) async -> Result {
        let mempool = await blockchain.mempool
        return .init(
            size: mempool.count,
            txs: mempool.map(\.id.displayHex)
        )
    }
}
