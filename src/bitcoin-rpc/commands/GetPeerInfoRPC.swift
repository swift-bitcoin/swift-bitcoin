public import class BitcoinTransport.NodeService
public import struct JSONRPC.GetPeerInfoRPC

extension GetPeerInfoRPC {
    public func run(node: NodeService) async -> Result {
        await node.peers.map { peer in
            ResultItem(id: peer.id, connectionType: peer.isIncoming ? .incoming : .outgoing)
        }
    }
}
