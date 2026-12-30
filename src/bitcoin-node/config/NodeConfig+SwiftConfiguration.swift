#if Server // Requires swift-nio and friends, gated by the Server trait: unavailable on WebAssembly.
    import ArgumentParser
    import BitcoinBase
    import BitcoinCrypto
    import BitcoinTransport
    import Configuration
    import Foundation
    import _NIOFileSystem

    extension NodeConfig {
        init(_ config: ConfigReader) throws(ConfigError) {
            let network =
                if let networkString = config.string(forKey: "network"), let n = Network(rawValue: networkString) {
                    n
                } else {
                    NodeConfig.default.network
                }

            let signetChallenge: String?
            if let signetChallengeHex = config.string(forKey: "signetChallenge") {
                guard network == .signet else {
                    throw .conflictingArguments("network=\(network)", "signetChallenge")
                }
                let signetChallengeData: [UInt8]
                do {
                    signetChallengeData = try Base16.decode(signetChallengeHex)
                } catch {
                    throw .invalidHexadecimalString("signetChallenge=\"\(signetChallengeHex)\"")
                }
                do {
                    _ = try Script(signetChallengeData)
                } catch {
                    throw .invalidScript("signetChallenge")
                }
                signetChallenge = signetChallengeHex
            } else {
                signetChallenge = NodeConfig.default.signetChallenge
            }

            let rpcHost = config.string(forKey: "rpc.host", default: NodeConfig.default.rpc.host)
            let rpcPort = config.int(forKey: "rpc.port", default: NodeConfig.default.rpc.port)
            let rpc = NodeConfig.RPCSettings(host: rpcHost, port: rpcPort)

            let dataLocation =
                if let dataLocationString = config.string(forKey: "dataLocation"),
                    let dl = DataLocation(dataLocationString)
                {
                    dl
                } else {
                    NodeConfig.default.dataLocation
                }

            guard
                config.string(forKey: "bind") == nil
                    || (config.string(forKey: "bind.host") == nil && config.string(forKey: "bind.port") == nil)
            else {
                throw .conflictingArguments("bind", "bind.host/port")
            }

            let bind =
                if let bindString = config.string(forKey: "bind"), let b = BindSettings(bindString) {
                    b
                } else if let bindHost = config.string(forKey: "bind.host") {
                    BindSettings(host: bindHost, port: config.int(forKey: "bind.port"))
                } else {
                    NodeConfig.default.bind
                }

            let connectPartA = config.stringArray(forKey: "connect")?.compactMap(RemotePeer.init)
            let connectPartB: [RemotePeer]? =
                if let connectHosts = config.stringArray(forKey: "connect.host"),
                    let connectPorts = config.intArray(forKey: "connect.port")
                {
                    zip(connectHosts, connectPorts).map { RemotePeer(host: $0.0, port: $0.1) }
                } else {
                    nil
                }
            let connect =
                if connectPartA == nil, connectPartB == nil {
                    NodeConfig.default.connect
                } else {
                    (connectPartA ?? []) + (connectPartB ?? [])
                }

            let autoConnect = config.bool(forKey: "autoConnect", default: NodeConfig.default.autoConnect)

            let logLevel =
                if let logLevelString = config.string(forKey: "logLevel"), let ll = LogLevel(rawValue: logLevelString) {
                    ll
                } else {
                    NodeConfig.default.logLevel
                }

            let metrics =
                if let metricsEndpoint = config.string(forKey: "metrics.endpoint") {
                    OTelMetrics(endpoint: metricsEndpoint)
                } else if config.bool(forKey: "metrics", default: false) {
                    OTelMetrics()
                } else {
                    NodeConfig.default.metrics
                }

            let enableProfiling = config.bool(forKey: "enableProfiling", default: NodeConfig.default.enableProfiling)

            let tracing =
                if let tracingEndpoint = config.string(forKey: "tracing.endpoint") {
                    OTelMetrics(endpoint: tracingEndpoint)
                } else if config.bool(forKey: "tracing", default: false) {
                    OTelMetrics()
                } else {
                    NodeConfig.default.tracing
                }

            let logging =
                if let loggingEndpoint = config.string(forKey: "logging.endpoint") {
                    OTelMetrics(endpoint: loggingEndpoint)
                } else if config.bool(forKey: "logging", default: false) {
                    OTelMetrics()
                } else {
                    NodeConfig.default.logging
                }

            let minRelayFeeRate = config.int(forKey: "minRelayFeeRate") ?? NodeConfig.default.minRelayFeeRate

            self.init(
                network: network, signetChallenge: signetChallenge, rpc: rpc, dataLocation: dataLocation, bind: bind,
                connect: connect, autoConnect: autoConnect, logLevel: logLevel, metrics: metrics,
                enableProfiling: enableProfiling,
                tracing: tracing, logging: logging, minRelayFeeRate: minRelayFeeRate)
        }
    }

    extension NodeConfig.DataLocation {
        init?(_ value: String) {
            switch value {
            case "in-memory":
                self = .inMemory
            case "default-path":
                self = .defaultPath
            default:
                let regex = #/custom\((.+)\)/#
                guard let match = try? regex.wholeMatch(in: value) else {
                    return nil
                }
                let customPathSubstring = match.1 // Substring
                let customPath = String(customPathSubstring)
                self = .custom(path: customPath)
            }
        }
    }

    extension NodeConfig.BindSettings {
        init?(_ bind: String) {
            if let (host, port) = IPv4Address.parse(bind) {
                self.init(host: host, port: port)
            } else if let (host, port) = IPv6Address.parse(bind) {
                self.init(host: host, port: port)
            } else {
                return nil
            }
        }
    }

    extension NodeConfig.RemotePeer {
        init?(_ bind: String) {
            if let (host, port) = IPv4Address.parse(bind) {
                self.init(host: host, port: port)
            } else if let (host, port) = IPv6Address.parse(bind) {
                self.init(host: host, port: port)
            } else {
                return nil
            }
        }
    }

    extension NodeConfig {
        static func loadConfiguration(_ configOptions: ConfigOptions) async throws(ValidationError) -> NodeConfig {
            let configPath: FilePath
            do {
                configPath = try await NodeConfig.checkLocation(configOptions.configPath)
            } catch {
                throw ValidationError(error)
            }

            let filePathJSON = configPath.appending("config.json")
            let fileProviderJSON: FileProvider<JSONSnapshot>
            do {
                fileProviderJSON = try await FileProvider<JSONSnapshot>(filePath: filePathJSON, allowMissing: true)
            } catch {
                throw ValidationError("Error opening/reading \(filePathJSON) file.\n\n\(error)")
            }

            let filePathSwift = configPath.appending("config.swift")
            let fileProviderSwift: FileProvider<SwiftSnapshot>
            do {
                fileProviderSwift = try await FileProvider<SwiftSnapshot>(filePath: filePathSwift, allowMissing: true)
            } catch {
                throw ValidationError("Error opening/reading \(filePathSwift) file.\n\n\(error)")
            }

            let config = ConfigReader(providers: [
                // First check command line arguments and environment variables.
                CommandLineArgumentsProvider(),
                EnvironmentVariablesProvider(),
                // Then check the config files for JSON and Swift.
                fileProviderJSON,
                fileProviderSwift,
                // Finally, use hardcoded defaults.
                InMemoryProvider(values: [:] /* No need for hardcoded values as NodeConfig handles defaults */),
            ])
            let nodeConfig: NodeConfig
            do {
                nodeConfig = try NodeConfig(config)
            } catch {
                throw ValidationError(error)
            }
            return nodeConfig
        }
    }
#endif
