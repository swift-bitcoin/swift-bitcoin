import AsyncAlgorithms
import BitcoinBase
import BitcoinBlockchain
import BitcoinCrypto
import Testing

/// The public API of ``BlockchainService``, as a consumer of the module uses it.
struct BlockchainAPITests {
    @Test func generateBlocksAndReadUnspentOutputs() async throws {
        let script = Script.payToPubkeyHash(SecretKey().publicKey)
        let blockchain = try await BlockchainService()

        let ids = try await blockchain.generateBlocks(3, to: script)
        #expect(ids.count == 3)
        #expect(await blockchain.height == 3)
        #expect(await blockchain.headerHeight == 3)
        #expect(await blockchain.tip == ids[2])
        #expect(await blockchain.blockID(at: 1) == ids[0])

        let block = try #require(await blockchain.block(for: ids[0]))
        let coin = try #require(try await blockchain.unspentOutput(for: block.txs[0].outpoint(0)))
        #expect(coin.output == block.txs[0].outs[0])
        #expect(coin.output.script == script)
        #expect(coin.height == 1)
        #expect(coin.isCoinbase)

        // An outpoint that was never created.
        #expect(try await blockchain.unspentOutput(for: block.txs[0].outpoint(1)) == nil)

        let info = try #require(await blockchain.blockInfo(for: ids[0]))
        #expect(info.height == 1)
        #expect(info.confirmations == 3)
        #expect(info.next == ids[1])
        #expect(info.status == .active)
        #expect(info.chainwork < (await blockchain.chainwork))
    }

    @Test func generatedBlocksAreReportedToSubscribers() async throws {
        let blockchain = try await BlockchainService()
        let updates = await blockchain.blockUpdates()
        let block = try await blockchain.generateBlock(to: .payToPubkeyHash(SecretKey().publicKey))
        var iterator = updates.makeAsyncIterator()
        let update = try #require(await iterator.next())
        #expect(update.block.id == block.id)
        #expect(update.height == 1)
    }

    @Test func undoLastBlockRestoresTheUnspentOutputs() async throws {
        let script = Script.payToPubkeyHash(SecretKey().publicKey)
        let blockchain = try await BlockchainService()
        try await blockchain.generateBlock(to: script)
        let block = try await blockchain.generateBlock(to: script)
        let outpoint = block.txs[0].outpoint(0)
        #expect(try await blockchain.unspentOutput(for: outpoint) != nil)

        try await blockchain.undoLastBlock()
        #expect(await blockchain.height == 1)
        #expect(try await blockchain.unspentOutput(for: outpoint) == nil)
    }

    #if Server // Persistent data locations are checked only with the Server trait; otherwise they fall back to memory.
        @Test func relativeDataDirectoryIsRejected() async throws {
            await #expect {
                _ = try await BlockchainService(config: .init(dataLocation: .custom(path: "relative/data")))
            } throws: { error in
                guard case .dataDirIssue = error as? BlockchainError else { return false }
                return true
            }
        }
    #endif

    @Test func signetPresets() throws {
        let defaultSignet = ConsensusParams.signet()
        #expect(defaultSignet.chain == "signet")
        #expect(defaultSignet.signetChallenge != nil)
        #expect(defaultSignet.assumeValid != nil)

        let custom = ConsensusParams.signet(challenge: [.constant(1)])
        #expect(custom.signetChallenge == [.constant(1)])
        #expect(custom.assumeValid == nil)
        #expect(custom.magicBytes != defaultSignet.magicBytes)

        #expect(ConsensusParams.mainnet.signetChallenge == nil)
        #expect(ConsensusParams.mainnet.difficultyAdjustmentInterval == 2016)
        #expect(Block.genesis(.mainnet).id == Block.genesis(.mainnet).id)
        #expect(Block.genesis(.mainnet) != Block.genesis(.testnet))
    }
}
