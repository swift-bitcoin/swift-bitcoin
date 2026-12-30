#if Server // Requires swift-nio/swift-lmdb (DB/Node/Chain functionality), gated by the Server trait: unavailable on WebAssembly.
    import ArgumentParser
    import JSONRPC

    struct GetHeader: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: GetBlockRPC.description
        )

        @OptionGroup var parent: Node

        @Argument(help: "A block identifier.")
        var blockID: String

        mutating func run() async throws {
            let request = JSONRPCRequest(.getHeader(.init(blockID: blockID)))
            try await sendRPC(host: parent.host, port: parent.resolvedPort, request: request)
        }
    }
#endif
