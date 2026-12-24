package import class BitcoinBlockchain.BlockchainService
package import struct JSONRPC.ReindexRPC

extension ReindexRPC {
    package func run(blockchain: BlockchainService) async {
        await blockchain.startReindex()
    }
}
