package import class BitcoinTransport.NodeService
package import struct JSONRPC.DisconnectPeerRPC

extension DisconnectPeerRPC {
    package func run(node: NodeService) async -> Bool {
        await node.removePeer(params.peerID)
    }
}
