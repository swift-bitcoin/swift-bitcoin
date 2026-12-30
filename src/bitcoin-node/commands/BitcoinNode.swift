import ArgumentParser

#if Server
    @main
    struct BitcoinNode: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "bcnode",
            abstract: "A Bitcoin server listening for RPC commands.",
            version: "1.0.0",
            subcommands: [Start.self, CheckConfig.self],
            defaultSubcommand: Start.self)
    }
#else
    // bcnode requires the Server trait (swift-nio and friends), unavailable e.g. on WebAssembly.
    @main struct BitcoinNodeStub {
        static func main() {
            fatalError("bcnode requires the Server trait (swift-nio and friends); unavailable on WebAssembly.")
        }
    }
#endif
