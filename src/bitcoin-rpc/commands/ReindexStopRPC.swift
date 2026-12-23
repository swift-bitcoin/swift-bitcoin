package import class BitcoinBlockchain.BlockchainService
package import struct JSONRPC.ReindexStopRPC

extension ReindexStopRPC {
    package func run(blockchain: BlockchainService) async {
        await blockchain.stopReindex()
    }
}
