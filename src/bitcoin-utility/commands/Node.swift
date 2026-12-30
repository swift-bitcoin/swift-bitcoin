#if Server // Requires swift-nio/swift-lmdb (DB/Node/Chain functionality), gated by the Server trait: unavailable on WebAssembly.
    import ArgumentParser
    import BitcoinBase
    import BitcoinCrypto
    import Foundation

    import enum BitcoinTransport.NodeNetwork

    struct Node: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Connects to a runing node and sends it an RPC command.",
            discussion: """
                Use one of the subcommands to specify which RPC method to call.
                """,
            subcommands: [
                Help.self,
                Status.self,
                Stop.self,
                StartP2P.self,
                StopP2P.self,
                Connect.self,
                DisconnectPeer.self,
                GetBlockHash.self,
                GetBlock.self,
                GetHeader.self,
                GenerateToAddress.self,
                GetBlockchainInfo.self,
                GetChainTips.self,
                GetMempool.self,
                GetPeerInfo.self,
                GetTransaction.self,
                SendTransaction.self,
                SendCommand.self,
                ReindexCommand.self,
                ReindexStatus.self,
                ReindexStop.self,
            ],
            defaultSubcommand: SendCommand.self
        )

        @Option(name: .shortAndLong, help: "The P2P network to connect to.")
        var network = Network.mainnet

        @Option(name: .long, help: "The optional signet challenge as hex string.")
        var signetChallenge: String?

        @Option(name: .shortAndLong, help: "The hostname or address of the RPC service to connect to.")
        var host = "0.0.0.0"

        @Option(
            name: .shortAndLong,
            help:
                "The server TCP port to connect to. Defaults to network's default port (\(NodeNetwork.mainnet.defaultRPCPort) for \(NodeNetwork.mainnet))"
        )
        var port: Int?

        var resolvedNetwork: NodeNetwork {
            get throws(ValidationError) {
                let challenge: Script?
                if let signetChallenge {
                    guard let parsedChallenge = [UInt8](hex: signetChallenge) else {
                        throw ValidationError("Invalid hexadecimal value: signet-challenge")
                    }
                    do {
                        challenge = try Script(parsedChallenge)
                    } catch {
                        throw ValidationError("Invalid script signet-challenge.")
                    }
                } else {
                    challenge = nil
                }
                return switch network {
                case .mainnet: .mainnet
                case .testnet: .testnet
                case .regtest: .regtest
                case .signet: .signet(challenge: challenge)
                }
            }
        }

        var resolvedPort: Int {
            get throws(ValidationError) {
                let resolvedNetwork = try resolvedNetwork
                return port ?? resolvedNetwork.defaultRPCPort
            }
        }
    }
#endif
