#if Server // Requires swift-nio/swift-lmdb (DB/Node/Chain functionality), gated by the Server trait: unavailable on WebAssembly.
    import ArgumentParser
    import BitcoinBase
    import BitcoinBlockchain
    import BitcoinTransport
    import Foundation
    import JSONRPC

    import struct Logging.Logger
    import struct _NIOFileSystem.FilePath

    struct ChainTips: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "tips",
            abstract: ""
        )

        @OptionGroup var parent: Chain

        mutating func run() async throws {
            let network = try parent.resolvedNetwork
            let blockchain = try await BlockchainService(
                params: network.consensusParams, config: .init(dataLocation: .defaultPath), logger: .init(label: "tips")
            )
            let tips = await blockchain.chainTips

            let printableTips = tips.map {
                let status: GetChainTipsRPC.Tip.Status =
                    switch $0.status {
                    case .active: .active
                    case .stale: .validFork
                    case .merkle: .validHeaders
                    case .header: .headersOnly
                    case .invalid: .invalid
                    }
                return GetChainTipsRPC.Tip(
                    height: $0.height, hash: $0.tip.displayHex, branchlen: $0.branchLength, status: status)
            }

            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted]
            let data = try encoder.encode(printableTips)
            print(String(data: data, encoding: .utf8)!)
        }
    }
#endif
