#if Server // Requires swift-nio and friends, gated by the Server trait: unavailable on WebAssembly.
    import ArgumentParser
    import Foundation

    struct CheckConfig: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Verifies the configuration file."
        )

        @OptionGroup var configOptions: ConfigOptions

        mutating func run() async throws(ValidationError) {
            let nodeConfig = try await NodeConfig.loadConfiguration(configOptions)
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try! encoder.encode(nodeConfig)
            print(String(data: data, encoding: .utf8)!)
            // debugPrint(nodeConfig)
        }
    }
#endif
