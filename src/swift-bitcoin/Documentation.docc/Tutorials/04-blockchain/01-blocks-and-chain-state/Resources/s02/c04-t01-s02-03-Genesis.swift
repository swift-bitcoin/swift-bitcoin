import ArgumentParser
import BitcoinBlockchain
import Foundation

struct Genesis: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Print facts about the regtest genesis block.")

    func run() async throws {
        let chain = try await BlockchainService()
        let chainName = await chain.params.chain
        print("Chain:", chainName)

        let genesis = await chain.genesisBlock
        print("ID:", genesis.id)
        print("Version:", genesis.version)
        print("Previous:", genesis.previous)
        print("Merkle root:", genesis.merkleRoot)
        print("Time:", Int(genesis.time.timeIntervalSince1970))
        print("Compact target (nBits):", String(format: "%08x", genesis.compactTarget))
        print("Target:", genesis.target.map(String.init) ?? "invalid encoding")
        print("Nonce:", genesis.nonce)

        let height = await chain.height
        print("Height:", height)
        let tip = await chain.tip
        print("Tip:", tip)
        let difficulty = await chain.difficulty
        print("Difficulty:", difficulty)

        let powLimit = await chain.params.powLimit
        let meetsTarget = genesis.id.satisfiesProofOfWork(compact: genesis.compactTarget, powLimit: powLimit)
        print("Proof of work valid:", meetsTarget)
    }
}
