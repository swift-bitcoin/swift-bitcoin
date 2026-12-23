package import class BitcoinTransport.NodeService
package import struct JSONRPC.GetPeerInfoRPC

extension GetPeerInfoRPC {
    package func run(node: NodeService) async -> Result {
        await node.peers.map { peer in
            ResultItem(id: peer.id, connectionType: peer.isIncoming ? .incoming : .outgoing)
        }
    }
}
