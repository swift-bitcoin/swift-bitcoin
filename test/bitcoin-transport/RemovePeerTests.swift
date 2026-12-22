import AsyncAlgorithms
import BitcoinBlockchain
import Testing

@testable import BitcoinTransport

struct RemovePeerTests {
    @Test("Removing a peer notifies subscribers once, however many times it's removed")
    func removeTwice() async throws {
        let node = await NodeService(
            blockchain: try await .init(params: .swiftTesting), config: .init(keepAliveFrequency: nil))
        let disconnections = await node.subscribeToDisconnections()
        let peer = await node.addPeer()
        let other = await node.addPeer()

        // Notifications are sent before removePeer returns, so read them concurrently.
        let notified = Task {
            var ids = [PeerID]()
            for await id in disconnections { ids.append(id) }
            return ids
        }
        #expect(await node.removePeer(peer))
        #expect(await !node.removePeer(peer))
        #expect(await node.removePeer(other))
        await node.unsubscribe(disconnections)
        #expect(await notified.value == [peer, other])
    }
}
