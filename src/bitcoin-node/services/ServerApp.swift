#if Server // Requires swift-nio and friends, gated by the Server trait: unavailable on WebAssembly.
    import AsyncAlgorithms
    import BitcoinBase
    import BitcoinBlockchain
    import BitcoinCrypto
    import BitcoinRPC
    import BitcoinTransport
    import Foundation
    import Instrumentation
    import JSONRPC
    import Logging
    import Metrics
    import NIOCore
    import NIOPosix
    import OTel
    import ProfileRecorderServer
    import ServiceLifecycle
    import SystemMetrics
    import Tracing
    import UnixSignals

    /// A top-level actor that composes and orchestrates the node’s services.
    ///
    /// ServerApp is responsible for:
    /// - Bootstrapping logging, metrics (StatsD), and optional profiling support.
    /// - Creating and wiring core services (BlockchainService, NodeService).
    /// - Hosting the JSON-RPC server (RPCService).
    /// - Managing the peer-to-peer listener (P2PService) and outbound peer clients (P2PClient).
    /// - Coordinating service lifecycles via ServiceLifecycle’s ServiceGroup, including graceful shutdown.
    ///
    /// Initialization parses the provided NodeConfig, selects the appropriate network
    /// (mainnet, testnet, regtest), prepares persistent data location, and builds the
    /// service graph. It then starts the service group and suspends until shutdown signals
    /// are received (SIGINT/SIGTERM) or a fatal failure occurs.
    ///
    /// Concurrency
    /// - This type is an actor. All mutable state (peer clients, pending connects, etc.)
    ///   is protected by the actor’s isolation.
    /// - Services that run on SwiftNIO event loops are created and managed here, while
    ///   inbound RPC calls into ServerApp hop across actor boundaries as needed.
    ///
    /// Lifecycle
    /// - After initialization completes, ServerApp awaits `serviceGroup.run()`; execution
    ///   resumes only when services shut down.
    /// - On shutdown, the blockchain service is asked to shut down and any metrics client
    ///   is cleanly closed.
    ///
    /// Configuration
    /// - Network and ports come from NodeConfig and NodeNetwork defaults:
    ///   - RPC: defaults to the network’s default RPC port unless overridden by the init `port`.
    ///   - P2P: defaults to the network’s default P2P port unless overridden via NodeConfig.BindSettings.
    /// - Metrics (StatsD) are enabled when NodeConfig.metrics is present.
    /// - Profiling is optionally enabled when NodeConfig.enableProfiling is true.
    /// - Tracing is optionally enabled when NodeConfig.tracing is present.
    /// - Logging is optionally enabled when NodeConfig.logging is present.
    /// - Auto-connect peers can be randomly selected from public peers or manually provided via NodeConfig.connect; ServerApp will chain
    ///   through these addresses, advancing on successful connection or failure.
    ///
    /// Exposed RPC operations handled directly by this actor
    /// - status (StatusRPC): Aggregates status from RPCService, P2PService, and all P2PClient instances.
    /// - stop: Triggers a graceful shutdown of the entire service group.
    /// - connect (ConnectRPC): Creates and starts a new outbound peer client and returns its PeerID.
    /// - start-p2p (StartP2PRPC): Starts a listener for inbound peer connections (if not already running).
    /// - stopP2P: Stops the P2P listener and removes all inbound peers.
    ///
    /// - Note: This actor owns the EventLoopGroup used by RPC and P2P services and must
    ///   outlive them for the duration of the process.
    ///
    /// - SeeAlso:
    ///   - NodeConfig for configuration options
    ///   - RPCService for JSON-RPC hosting
    ///   - P2PService and P2PClient for peer-to-peer networking
    ///   - StatusRPC, ConnectRPC, StartP2PRPC for RPC command interfaces
    actor ServerApp {
        init(_ config: NodeConfig) async throws(ServerError) {
            var otelConfig = OTel.Configuration.default
            otelConfig.serviceName = "swift-bitcoin"
            if let loggingConfig = config.logging {
                otelConfig.logs.enabled = true
                otelConfig.logs.otlpExporter.protocol = .grpc
                otelConfig.logs.otlpExporter.endpoint = loggingConfig.endpoint
            }
            if let metricsConfig = config.metrics {
                otelConfig.metrics.enabled = true
                otelConfig.metrics.otlpExporter.protocol = .grpc
                otelConfig.metrics.otlpExporter.endpoint = metricsConfig.endpoint
            }
            if let tracingConfig = config.tracing {
                otelConfig.traces.enabled = true
                otelConfig.traces.otlpExporter.protocol = .grpc
                otelConfig.traces.otlpExporter.endpoint = tracingConfig.endpoint
            }

            var telemetryServices: [ServiceGroupConfiguration.ServiceConfiguration] = []

            // Resolve Logger (OTel, Stdout, Multiplexed, or NoOp)

            // TODO-086: Add explicit stdout logging option
            let logToStdout = config.logging != nil || config.logging == nil

            let otelLogFactory: (@Sendable (String) -> any LogHandler)?
            if config.logging != nil {
                let otelLoggingBackend: (factory: @Sendable (String) -> any LogHandler, service: any Service)
                do {
                    otelLoggingBackend = try OTel.makeLoggingBackend(configuration: otelConfig)
                } catch {
                    //logger.error("Telemetry initialization error: \(error)")
                    throw .telemetryInitError(error)
                }
                otelLogFactory = otelLoggingBackend.factory
                telemetryServices.append(
                    .init(
                        service: otelLoggingBackend.service, successTerminationBehavior: .ignore,
                        failureTerminationBehavior: .ignore))
            } else {
                otelLogFactory = nil
            }

            let loggerFactory: @Sendable (String) -> any LogHandler =
                switch (otelLogFactory, logToStdout) {
                case (let otelLogFactory?, true):
                    { [metadataProvider = OTel.makeLoggingMetadataProvider()] label in
                        MultiplexLogHandler([
                            StreamLogHandler.standardOutput(label: label, metadataProvider: metadataProvider),
                            otelLogFactory(label),
                        ])
                    }
                case (let otelLogFactory?, false):
                    otelLogFactory
                case (nil, true):
                    StreamLogHandler.standardOutput(label:)
                case (nil, false):
                    { _ in SwiftLogNoOpLogHandler() }
                }

            LoggingSystem.bootstrap(loggerFactory)

            var logger = Logger(label: otelConfig.serviceName)
            logger.logLevel = .init(config.logLevel)
            self.logger = logger

            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            guard let configStringData = try? encoder.encode(config),
                let configString = String(data: configStringData, encoding: .utf8)
            else {
                fatalError("Could not encode configuration")
            }
            logger.info("\(configString)")

            if config.enableProfiling {
                logger.info("Profiling capability enabled as per configuration")
                async let _ = ProfileRecorderServer(configuration: .parseFromEnvironment()).runIgnoringFailures(
                    logger: logger)
            }

            let metricsFactory: any MetricsFactory
            if let metricsConfig = config.metrics {
                logger.info(
                    "Metrics enabled as per OpenTelemetry (OTLP) configuration with gRPC endpoint \(metricsConfig.endpoint)"
                )
                let otelMetricsBackend: (factory: any MetricsFactory, service: any Service)
                do {
                    otelMetricsBackend = try OTel.makeMetricsBackend(configuration: otelConfig)
                } catch {
                    logger.error("Telemetry initialization error: \(error)")
                    throw .telemetryInitError(error)
                }

                metricsFactory = otelMetricsBackend.factory
                MetricsSystem.bootstrap(metricsFactory)
                // Configure SystemMetrics monitoring with an explicit metrics factory
                let systemMetricsMonitor = SystemMetricsMonitor(
                    configuration: .init(pollInterval: .seconds(30)),
                    metricsFactory: otelMetricsBackend.factory,
                    logger: logger
                )
                telemetryServices.append(
                    .init(
                        service: otelMetricsBackend.service, successTerminationBehavior: .ignore,
                        failureTerminationBehavior: .ignore))
                telemetryServices.append(
                    .init(
                        service: systemMetricsMonitor, successTerminationBehavior: .ignore,
                        failureTerminationBehavior: .ignore))
            } else {
                metricsFactory = NOOPMetricsHandler.instance
            }

            let tracer: any Tracer
            if let tracingConfig = config.tracing {
                logger.info(
                    "Distributed tracing enabled as per OpenTelemetry (OTLP) configuration with gRPC endpoint \(tracingConfig.endpoint)"
                )
                let otelTracingBackend: (factory: any Tracer, service: any Service)
                do {
                    otelTracingBackend = try OTel.makeTracingBackend(configuration: otelConfig)
                } catch {
                    logger.error("Telemetry initialization error: \(error)")
                    throw .telemetryInitError(error)
                }
                tracer = otelTracingBackend.factory
                InstrumentationSystem.bootstrap(otelTracingBackend.factory)
                telemetryServices.append(
                    .init(
                        service: otelTracingBackend.service, successTerminationBehavior: .ignore,
                        failureTerminationBehavior: .ignore))
            } else {
                tracer = NoOpTracer()
            }

            let challenge: Script?
            if let signetChallenge = config.signetChallenge {
                guard let parsedChallenge = [UInt8](hex: signetChallenge) else {
                    throw .configurationError("signetChallenge - Invalid hex string.")
                }
                do {
                    challenge = try Script(parsedChallenge)
                } catch {
                    throw .configurationError("signetChallenge - Invalid script.")
                }
            } else {
                challenge = nil
            }
            network =
                switch config.network {
                case .mainnet: .mainnet
                case .testnet: .testnet
                case .regtest: .regtest
                case .signet: .signet(challenge: challenge)
                }
            let dataLocation = BlockchainService.Config.DataLocation(config.dataLocation)
            let port = config.rpc.port // ?? network.defaultRPCPort

            let minRelayFeeRate = FeeRate(satoshisPerKilovirtualByte: Amount(satoshis: config.minRelayFeeRate))
            let blockchain: BlockchainService
            do {
                blockchain = try await BlockchainService(
                    params: network.consensusParams,
                    config: .init(dataLocation: dataLocation, minRelayFeeRate: minRelayFeeRate),
                    logger: logger
                )
            } catch {
                logger.error("Blockchain initialization error: \(error)")
                throw .blockchainInitError(error)
            }

            let node = await NodeService(blockchain: blockchain, config: .init(network: network), logger: logger)
            self.node = node

            eventLoopGroup = MultiThreadedEventLoopGroup(numberOfThreads: System.coreCount)

            rpcService = RPCService(
                host: config.rpc.host, port: port, eventLoopGroup: eventLoopGroup, node: node, blockchain: blockchain,
                logger: logger)

            var services: [ServiceGroupConfiguration.ServiceConfiguration] = []

            if !telemetryServices.isEmpty {
                let telemetryGroup = ServiceGroup(
                    configuration: .init(services: telemetryServices, logger: logger)
                )
                services.append(.init(service: telemetryGroup, serviceName: "Telemetry"))
            }

            // services.append(.init(service: node, successTerminationBehavior: .gracefullyShutdownGroup, failureTerminationBehavior: .cancelGroup))

            if let bind = config.bind {
                let p2pService = P2PService(
                    eventLoopGroup: eventLoopGroup, node: node, logger: logger, host: bind.host ?? "0.0.0.0",
                    port: bind.port ?? network.defaultP2PPort)
                self.p2pService = p2pService
                services.append(
                    .init(
                        service: p2pService, successTerminationBehavior: .ignore,
                        failureTerminationBehavior: .gracefullyShutdownGroup))
            }

            services.append(
                .init(
                    service: rpcService, successTerminationBehavior: .gracefullyShutdownGroup,
                    failureTerminationBehavior: .cancelGroup))

            serviceGroup = ServiceGroup(
                configuration: .init(
                    services: services,
                    gracefulShutdownSignals: [.sigint, .sigterm],
                    cancellationSignals: [.sigquit],
                    logger: logger
                ))

            let autoConnectAddresses =
                if config.autoConnect && config.connect.isEmpty {
                    network.autoconnectPeers.shuffled()
                } else {
                    config.connect.map {
                        ($0.host, $0.port ?? network.defaultP2PPort)
                    }
                }

            let autoConnectService = AutoConnectService(
                addresses: autoConnectAddresses, services: serviceGroup, eventLoopGroup: eventLoopGroup, node: node,
                logger: logger)
            await serviceGroup.addServiceUnlessShutdown(
                .init(
                    service: autoConnectService, successTerminationBehavior: .ignore,
                    failureTerminationBehavior: .cancelGroup))

            // All instance variables initialized, time to set some call backs
            await rpcService.setServerApp(self)

            do {
                // Use withMetricsFactory to make the OTel factory available as a task-local
                // for any Metric objects created during the service group's run
                try await withMetricsFactory(metricsFactory) {
                    try await withTracer(tracer) {
                        try await serviceGroup.run()
                    }
                }
            } catch {
                logger.error("Error running the service group: \(error)")
                throw .serviceGroupRunError(error)
            }

            // Execution will only continue here after service group shuts down
            await rpcService.unsetServerApp()
            self.node = nil
            await blockchain.shutdown()
        }

        private let logger: Logger
        private let network: NodeNetwork
        private var node: NodeService?
        private let rpcService: RPCService
        private var p2pService: P2PService? = nil

        private let eventLoopGroup: any EventLoopGroup
        private let serviceGroup: ServiceGroup

        /// Aggregates a snapshot of the node’s status across services.
        ///
        /// - Returns: A StatusRPC.Result that includes:
        ///   - RPC server listening state and connection counters.
        ///   - P2P listener state (if running) and connection counters.
        ///   - A sorted list of outbound P2P client statuses by PeerID.
        func rpcStatus() async -> StatusRPC.Result {
            guard let node else { preconditionFailure() }

            let status = await rpcService.status

            let p2pClientStatus = await node.peers.filter { !$0.isIncoming }.map {
                StatusRPC.Result.P2PClient(
                    peerID: $0.id, connected: true, remoteHost: $0.host, remotePort: $0.port, localPort: -1)
            }

            // Collect P2P Client Services' statuses in order
            /*
             let p2pClientStatus = await withTaskGroup(of: (PeerID, StatusRPC.Result.P2PClient).self, returning: [StatusRPC.Result.P2PClient].self) { group in
             for client in p2pClients.values {
             group.addTask {
             let status = await client.status
             return (status.peerID, status)
             }
             }
             // Let's sort clients by their ID
             var items = [(PeerID, StatusRPC.Result.P2PClient)]()
             for await result in group {
             // result.1.peerID = result.0 // Set the peerID inside the struct
             items.append(result)
             }
             return items.sorted(by: { $0.0 < $1.0 }).map(\.1) // Get rid of the tuple index
             }
             */

            let p2pStatus =
                await p2pService?.status
                ?? .init(
                    listening: false, host: nil, port: nil, overallConnections: -1, sessionConnections: -1,
                    activeConnections: -1)

            // Execute RPC Command
            return await StatusRPC().run(rpcStatus: status, p2pStatus: p2pStatus, p2pClientStatus: p2pClientStatus)
        }

        /// Initiates graceful shutdown of the entire service group.
        ///
        /// This is invoked by the JSON-RPC `stop` command and results in the RPC server
        /// closing, P2P services stopping, and the blockchain service shutting down cleanly.
        func rpcStop() async {
            await serviceGroup.triggerGracefulShutdown()
        }

        /// Connects to a remote peer and starts a new outbound P2P client.
        ///
        /// - Parameter params: Host and port for the remote peer (ConnectRPC.Params).
        /// - Returns: The new peer’s numeric ID (PeerID) on success.
        /// - Throws: JSONRPCResponse.Error if the connection cannot be started.
        func rpcConnect(_ params: ConnectRPC.Params) async throws(JSONRPCResponse.Error) -> ConnectRPC.Result {
            guard let node else { preconditionFailure() }

            let service = await P2PClient(
                eventLoopGroup: eventLoopGroup, node: node, logger: logger, host: params.host,
                port: params.port ?? network.defaultP2PPort)
            // A peer's failure ends just that peer, never the node.
            let config = ServiceGroupConfiguration.ServiceConfiguration(
                service: service, successTerminationBehavior: .ignore, failureTerminationBehavior: .ignore)
            await serviceGroup.addServiceUnlessShutdown(config)
            return service.peerID
        }

        /// Starts the inbound P2P listener if it is not already running.
        ///
        /// - Parameter params: The bind host and port for the P2P listener (StartP2PRPC.Params).
        /// - Note: If the listener is already running, this call logs a warning and does nothing.
        func rpcStartP2P(_ params: StartP2PRPC.Params) async {
            guard let node else { preconditionFailure() }

            guard p2pService == nil else {
                logger.warning("Already listening for incoming peer-to-peer connections")
                return
            }
            let p2pService = P2PService(
                eventLoopGroup: eventLoopGroup, node: node, logger: logger, host: params.host, port: params.port)
            self.p2pService = p2pService
            let config = ServiceGroupConfiguration.ServiceConfiguration(
                service: p2pService, successTerminationBehavior: .ignore)
            await serviceGroup.addServiceUnlessShutdown(config)
        }

        /// Stops the inbound P2P listener and clears all inbound peers.
        ///
        /// - Throws: JSONRPCResponse.Error if the listener cannot be stopped.
        /// - Note: If the listener is already stopped, this call logs a warning and returns.
        func rpcStopP2P() async throws(JSONRPCResponse.Error) {
            guard let node else { preconditionFailure() }

            guard let p2pService else {
                logger.warning("Peer-to-peer service already stopped – ignoring")
                return
            }
            do {
                try await p2pService.stopListening()
            } catch {
                throw .init(.internalError, error.localizedDescription)
            }
            await node.removeAllPeers(incomingOnly: true)
            self.p2pService = nil
        }
    }

    extension BlockchainService.Config.DataLocation {
        /// Maps the application’s NodeConfig.DataLocation to the blockchain service’s data location.
        ///
        /// - Parameter dataLocation: The app-level data location setting.
        /// - Note: `.custom(path:)` is forwarded as-is to the underlying service.
        init(_ dataLocation: NodeConfig.DataLocation) {
            self =
                switch dataLocation {
                case .inMemory: .inMemory
                case .defaultPath: .defaultPath
                case .custom(let path): .custom(path: path)
                }
        }
    }

    enum ServerError: Error {
        case configurationError(String)
        case blockchainInitError(BlockchainError)
        case telemetryInitError(any Error)
        case serviceGroupRunError(any Error)
    }
#endif
