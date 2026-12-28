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
        print("Time:", Int(genesis.time.timeIntervalSince1970))
        print("Compact target (nBits):", String(format: "%08x", genesis.compactTarget))
        print("Target:", genesis.target.map(String.init) ?? "invalid encoding")
        print("Nonce:", genesis.nonce)
    }
}
