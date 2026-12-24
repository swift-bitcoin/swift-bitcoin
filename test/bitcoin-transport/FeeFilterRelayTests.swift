import AsyncAlgorithms
import BitcoinBase
import BitcoinBlockchain
import BitcoinCrypto
import BitcoinWallet
import Testing

@testable import BitcoinTransport

/// Checks that a node announces a transaction only to peers whose BIP133 fee filter it passes.
struct FeeFilterRelayTests {
    let key = SecretKey()

    /// Spends `prevout` to a taproot key, paying `fee`.
    func spend(_ outpoint: Outpoint, _ prevout: TransactionOutput, fee: Amount) throws -> Transaction {
        let tx = Transaction(
            ins: [.init(outpoint: outpoint)],
            outs: [.init(value: prevout.value - fee, script: .payToTaproot(internalKey: key.xOnlyPublicKey))])
        var signer = TransactionSigner(tx: tx, prevouts: [prevout], sighashType: nil)
        return try signer.sign(input: 0, with: key)
    }

    /// Adds a peer that has sent `version` and a `feefilter` with the given rate.
    func addPeer(to node: NodeService, feeFilterRate: FeeRate) async throws -> PeerID {
        let id = await node.addPeer()
        try await node.processMessage(
            .init(
                .version,
                payload: VersionMessage(
                    services: [.network, .witness], nonce: .random(in: 1...UInt64.max), startHeight: 0
                ).data, magicBytes: NodeNetwork.regtest.magicBytes), from: id)
        try await node.processMessage(
            .init(
                .feefilter, payload: FeeFilterMessage(feeRate: feeFilterRate).data,
                magicBytes: NodeNetwork.regtest.magicBytes), from: id)
        #expect(await node.state.peers[id]?.feeFilterRate == feeFilterRate)
        return id
    }

    func announcedWitnessID(_ message: NetworkMessage?) throws -> WitnessTransactionIdentifier? {
        let message = try #require(message)
        #expect(message.command == .inv)
        let inventory = try InventoryMessage(message.payload)
        let item = try #require(inventory.items.first)
        #expect(item.type == .witnessTransaction)
        return WitnessTransactionIdentifier(item.hash)
    }

    @Test("A transaction isn't announced to a peer whose fee filter it doesn't pass")
    func relay() async throws {
        let chain = try await BlockchainService(params: .swiftTesting)
        let block = try await chain.generateBlock(to: Script.payToTaproot(internalKey: key.xOnlyPublicKey))
        let node = await NodeService(blockchain: chain, config: .init(network: .regtest, keepAliveFrequency: nil))

        let lowPeer = try await addPeer(to: node, feeFilterRate: .init(satoshisPerVirtualByte: 1))
        let highPeer = try await addPeer(to: node, feeFilterRate: .init(satoshisPerVirtualByte: 100))
        var lowOut = await node.channel(for: lowPeer).makeAsyncIterator()
        var highOut = await node.channel(for: highPeer).makeAsyncIterator()

        // About 10 sat/vB: passes the low peer's filter, not the high peer's.
        let coinbase = block.txs[0]
        let cheap = try spend(coinbase.outpoint(0), coinbase.outs[0], fee: 1_000)
        try await chain.addTransaction(cheap)
        #expect(try announcedWitnessID(await lowOut.next()) == cheap.witnessID)

        // About 1,000 sat/vB: passes both filters.
        let generous = try spend(cheap.outpoint(0), cheap.outs[0], fee: 100_000)
        try await chain.addTransaction(generous)
        // The high peer's first announcement is the generous transaction: the cheap one was filtered out.
        #expect(try announcedWitnessID(await highOut.next()) == generous.witnessID)
        #expect(try announcedWitnessID(await lowOut.next()) == generous.witnessID)
    }

    @Test("A peer without a fee filter passes every transaction")
    func noFilter() async throws {
        let node = await NodeService(blockchain: try await BlockchainService(), config: .init())
        let id = await node.addPeer()
        let peer = try #require(await node.state.peers[id])
        #expect(peer.feeFilterRate == nil)
        #expect(peer.passesFeeFilter(fee: .zero, virtualSize: 200))
    }
}
