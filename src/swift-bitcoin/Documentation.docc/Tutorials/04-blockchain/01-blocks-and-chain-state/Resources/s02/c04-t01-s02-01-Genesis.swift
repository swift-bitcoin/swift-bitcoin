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
    }
}
