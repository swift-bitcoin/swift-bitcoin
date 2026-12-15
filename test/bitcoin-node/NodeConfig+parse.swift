import Foundation
import Testing

@testable import BitcoinNode

@Suite("NodeConfig.parse")
struct NodeConfigParseTests {
    /// `.swift` configuration files are evaluated by the `swift` interpreter, which `NodeConfig.parse` looks up on `PATH`.
    private static let swiftIsOnPath: Bool = {
        let fileManager = FileManager.default
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        return path.split(separator: ":").contains { fileManager.isExecutableFile(atPath: "\($0)/swift") }
    }()

    @Test(.enabled(if: NodeConfigParseTests.swiftIsOnPath, "Requires the `swift` interpreter on `PATH`."))
    func loadsSwiftConfigFile() async throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        // The script that evaluates the file has no imports of its own besides the ones it adds itself.
        let configFile = """
            let config = NodeConfig(
                network: .regtest,
                rpc: NodeConfig.RPCSettings(host: "127.0.0.1", port: 18444),
                autoConnect: false,
                feeRate: 7
            )
            """
        try configFile.write(
            to: directory.appendingPathComponent("config.swift"), atomically: true, encoding: .utf8)

        let config = try await NodeConfig.parse(directory.path)

        #expect(config.network == .regtest)
        #expect(config.rpc.host == "127.0.0.1")
        #expect(config.rpc.port == 18444)
        #expect(!config.autoConnect)
        #expect(config.feeRate == 7)
    }

    @Test func rejectsConfigFileThatIsNotUTF8() async throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        // Every byte value, so the file cannot be valid UTF-8.
        try Data(UInt8.min...UInt8.max).write(to: directory.appendingPathComponent("config.swift"))

        do {
            _ = try await NodeConfig.parse(directory.path)
            Issue.record("Expected an error for a configuration file that is not UTF-8.")
        } catch NodeConfig.ParseError.swiftConfigError {
            // Expected.
        }
    }

    private static func makeTemporaryDirectory() throws -> URL {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory.appendingPathComponent(
            "swift-bitcoin-tests-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
