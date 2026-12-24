package import class BitcoinBlockchain.BlockchainService
package import struct JSONRPC.ReindexStatusRPC

extension ReindexStatusRPC {
    package func run(blockchain: BlockchainService) async -> Result {
        await blockchain.isReindexing
    }
}
