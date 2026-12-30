#if Server // Exercises Server-trait (swift-nio et al.) functionality: unavailable on WebAssembly.
    import Foundation
    import Testing

    @testable import BitcoinNode

    @Suite("NodeConfig.loadConfiguration")
    struct NodeConfigLoadConfigurationTests {
        /// `.swift` configuration files are evaluated by the `swift` interpreter, which `SwiftSnapshot` looks up on `PATH`.
        private static let swiftIsOnPath: Bool = {
            #if os(macOS) || os(Linux)
                let fileManager = FileManager.default
                let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
                return path.split(separator: ":").contains { fileManager.isExecutableFile(atPath: "\($0)/swift") }
            #else
                return false
            #endif
        }()

        @Test(
            .enabled(if: NodeConfigLoadConfigurationTests.swiftIsOnPath, "Requires the `swift` interpreter on `PATH`.")
        )
        func loadsSwiftConfigFile() async throws {
            let directory = try Self.makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }

            // The script that evaluates the file has no imports of its own besides the ones it adds itself.
            let configFile = """
                let config = NodeConfig(
                    network: .regtest,
                    rpc: NodeConfig.RPCSettings(host: "127.0.0.1", port: 18444),
                    autoConnect: false,
                    minRelayFeeRate: 7
                )
                """
            try configFile.write(
                to: directory.appendingPathComponent("config.swift"), atomically: true, encoding: .utf8)

            let config = try await Self.loadConfiguration(directoryPath: directory.path)

            #expect(config.network == .regtest)
            #expect(config.rpc.host == "127.0.0.1")
            #expect(config.rpc.port == 18444)
            #expect(!config.autoConnect)
            #expect(config.minRelayFeeRate == 7)
        }

        @Test func loadsJSONConfigFile() async throws {
            let directory = try Self.makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }

            // The configuration reader flattens nested objects into dot separated keys, i.e. `rpc.host`.
            let configFile = """
                {
                    "network": "regtest",
                    "rpc": { "host": "127.0.0.1", "port": 18444 },
                    "autoConnect": false,
                    "minRelayFeeRate": 7
                }
                """
            try configFile.write(
                to: directory.appendingPathComponent("config.json"), atomically: true, encoding: .utf8)

            let config = try await Self.loadConfiguration(directoryPath: directory.path)

            #expect(config.network == .regtest)
            #expect(config.rpc.host == "127.0.0.1")
            #expect(config.rpc.port == 18444)
            #expect(!config.autoConnect)
            #expect(config.minRelayFeeRate == 7)
        }

        @Test func usesDefaultsWhenNoConfigurationFilesExist() async throws {
            let directory = try Self.makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }

            let config = try await Self.loadConfiguration(directoryPath: directory.path)

            #expect(config.network == NodeConfig.default.network)
            #expect(config.rpc.host == NodeConfig.default.rpc.host)
            #expect(config.rpc.port == NodeConfig.default.rpc.port)
            #expect(config.autoConnect == NodeConfig.default.autoConnect)
            #expect(config.minRelayFeeRate == NodeConfig.default.minRelayFeeRate)
        }

        @Test func rejectsConfigFileThatIsNotUTF8() async throws {
            let directory = try Self.makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }

            // Every byte value, so the file cannot be valid UTF-8.
            try Data(UInt8.min...UInt8.max).write(to: directory.appendingPathComponent("config.swift"))

            do {
                _ = try await Self.loadConfiguration(directoryPath: directory.path)
                Issue.record("Expected an error for a configuration file that is not UTF-8.")
            } catch {
                #expect("\(error)".contains("config.swift"))
            }
        }

        private static func loadConfiguration(directoryPath: String) async throws -> NodeConfig {
            var options = ConfigOptions()
            options.configPath = directoryPath
            return try await NodeConfig.loadConfiguration(options)
        }

        private static func makeTemporaryDirectory() throws -> URL {
            let fileManager = FileManager.default
            let directory = fileManager.temporaryDirectory.appendingPathComponent(
                "swift-bitcoin-tests-\(UUID().uuidString)", isDirectory: true)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            return directory
        }
    }
#endif
