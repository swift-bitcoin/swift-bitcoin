#if Server // Requires swift-nio/swift-lmdb (DB/Node/Chain functionality), gated by the Server trait: unavailable on WebAssembly.
    import ArgumentParser
    import BitcoinBlockchain
    import BitcoinTransport
    import Foundation
    import Logging

    import struct _NIOFileSystem.FilePath

    struct Reindex: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: ""
        )

        @OptionGroup var parent: Chain

        @Option var decodeOnly = false
        @Option var headersOnly = false

        mutating func run() async throws {
            var logger = Logger(label: "reindex")
            logger.logLevel = .info
            let network = try parent.resolvedNetwork
            let blockchain = try await BlockchainService(
                params: network.consensusParams, config: .init(dataLocation: .defaultPath), logger: logger)
            try await blockchain.reindex(decodeOnly: decodeOnly, headersOnly: headersOnly)
        }
    }
#endif
