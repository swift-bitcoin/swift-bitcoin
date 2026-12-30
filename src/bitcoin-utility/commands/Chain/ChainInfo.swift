#if Server // Requires swift-nio/swift-lmdb (DB/Node/Chain functionality), gated by the Server trait: unavailable on WebAssembly.
    import ArgumentParser
    import BitcoinBlockchain
    import BitcoinTransport
    import Foundation

    import struct Logging.Logger
    import struct _NIOFileSystem.FilePath

    struct ChainInfo: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "info",
            abstract: ""
        )

        @OptionGroup var parent: Chain

        mutating func run() async throws {
            let network = try parent.resolvedNetwork
            let blockchain = try await BlockchainService(
                params: network.consensusParams, config: .init(dataLocation: .defaultPath), logger: .init(label: ""))
            print(
                """
                Headers: \(await blockchain.headerHeight)
                Blocks: \(await blockchain.height)
                """)
        }
    }
#endif
