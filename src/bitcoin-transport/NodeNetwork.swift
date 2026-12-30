public import struct BitcoinBase.Script
public import struct BitcoinBlockchain.ConsensusParams

/// A Bitcoin network a node can be part of.
public enum NodeNetwork: Sendable {
    /// The main network.
    case mainnet

    /// Test network 4 ([BIP94]).
    ///
    /// [BIP94]: https://github.com/bitcoin/bips/blob/master/bip-0094.mediawiki
    case testnet

    /// The regression-test network, a private network whose blocks anyone can mine at once.
    case regtest

    /// A signet ([BIP325]): a test network whose blocks are signed to satisfy a challenge script.
    ///
    /// - Parameter challenge: The challenge script, or `nil` for the default signet.
    ///
    /// [BIP325]: https://github.com/bitcoin/bips/blob/master/bip-0325.mediawiki
    case signet(challenge: Script?)

    /// The 4 bytes that start every message on the network, read as a little-endian integer.
    public var magicBytes: UInt32 {
        // TODO-008: Derive signet genesis block and message header
        consensusParams.magicBytes
    }

    package var defaultRPCPort: Int {
        switch self {
        case .mainnet: 8332
        //case .testnet3: 18332
        case .testnet: 48332
        case .regtest: 18443
        case .signet: 38332
        }
    }

    /// The port nodes on the network listen on by default.
    public var defaultP2PPort: Int {
        switch self {
        case .mainnet: 8333
        //case .testnet3: 18333
        case .testnet: 48333
        case .regtest: 18444
        case .signet: 38333
        }
    }

    /// Nodes to connect to when starting with no peers.
    package var autoconnectPeers: [(host: String, port: Int)] {
        switch self {
        case .testnet:
            [
                // Taken from https://github.com/bitcoin/bitcoin/blob/e221b2524659d22cc5a2b0d0023254115a7a5622/contrib/seeds/nodes_testnet4.txt
                ("2.59.134.244", 48333),
                ("5.182.4.106", 48333),
                ("18.189.156.102", 48333),
                ("31.57.46.104", 48333),
                ("35.201.167.154", 48333),
                ("38.102.86.40", 48333),
                ("38.111.111.224", 48333),
                ("38.121.43.211", 48333),
                ("45.41.204.15", 48333),
                ("45.41.204.28", 48333),
                ("45.94.168.5", 48333),
                ("50.19.171.211", 48333),
                ("51.158.61.33", 48333),
                ("62.164.218.78", 48333),
                ("69.26.129.172", 48333),
                ("74.48.195.218", 48333),
                ("74.133.9.162", 48333),
                ("80.253.94.252", 48333),
                ("82.67.102.15", 48333),
                ("89.166.29.73", 48333),
                ("94.183.188.204", 48333),
                ("95.141.35.117", 48333),
                ("103.99.168.207", 48333),
                ("103.99.171.212", 48333),
                ("103.165.192.207", 48333),
                ("103.165.192.208", 48333),
                ("103.232.248.31", 48333),
                ("104.194.153.147", 48333),
                ("104.237.131.138", 48333),
                ("107.189.25.136", 48333),
                ("108.171.193.104", 48333),
                ("109.123.236.96", 48333),
                ("134.195.88.56", 48333),
                ("135.180.99.74", 48333),
                ("144.76.2.169", 48333),
                ("158.220.90.103", 48333),
                ("165.227.226.132", 48333),
                ("168.119.11.220", 48333),
                ("172.86.95.71", 48333),
                ("172.93.167.68", 48333),
                ("172.93.167.89", 48333),
                ("181.174.164.74", 48333),
                ("185.232.70.226", 48333),
                ("185.254.97.76", 48333),
                ("203.132.94.196", 48333),
                ("208.68.4.71", 48333),
                ("217.31.57.128", 48333),
                ("222.66.94.2", 48333),
            ]
        case .signet(let challenge):
            if challenge == nil {
                [
                    ("[fc10:efa7:ca6:1548:f8c:6bb9:1cc4:63ae]", 38333),
                    ("[fc1f:22c3:95dc:a3af:4a93:8251:beb9:1858]", 38333),
                    ("18.142.242.1", 38333),
                    ("34.171.112.142", 38333),
                    ("35.217.13.118", 38333),
                    ("38.247.82.124", 38333),
                    ("45.94.168.5", 38333),
                    ("51.210.144.135", 38333),
                    ("54.151.174.170", 38333),
                    ("66.254.43.122", 38333),
                    ("72.48.253.168", 38333),
                    ("81.17.97.236", 38333),
                    ("91.134.73.14", 38333),
                    ("95.141.35.117", 38333),
                    ("129.226.149.150", 38333),
                    ("131.153.11.131", 38333),
                    ("135.180.99.74", 38333),
                    ("136.144.237.250", 38333),
                    ("144.24.238.157", 38333),
                    ("144.24.241.206", 38333),
                    ("144.76.2.169", 38333),
                    ("147.182.229.68", 38333),
                    ("152.53.52.229", 38333),
                    ("153.126.143.201", 38333),
                    ("159.223.59.213", 38333),
                    ("170.75.172.6", 38333),
                    ("172.105.179.233", 38333),
                    ("175.110.114.74", 38333),
                    ("178.250.189.42", 38333),
                    ("188.213.140.180", 38333),
                    ("194.163.134.64", 38333),
                    ("195.201.164.54", 38333),
                    ("202.61.205.162", 38333),
                    ("206.162.217.86", 38333),
                    ("208.68.4.71", 38333),
                    ("209.141.62.48", 38333),
                    ("213.22.195.68", 38333),
                ]
            } else {
                []
            }
        case .mainnet:
            [
                ("5.59.96.54", 8333),
                ("5.128.87.126", 8333),
                ("5.186.40.82", 8333),
                ("5.186.63.8", 8333),
                ("8.9.160.156", 8333),
                ("8.211.63.145", 8333),
                ("12.1.162.60", 8333),
                ("14.161.253.253", 8333),
                ("23.16.135.74", 8333),
                ("23.175.0.202", 8333),
                ("23.175.0.220", 8333),
                ("23.245.136.142", 8333),
                ("23.245.201.64", 8333),
                ("24.0.172.43", 8333),
                ("24.35.81.15", 8333),
                ("24.36.120.129", 8333),
                ("24.49.240.218", 8333),
                ("24.78.60.65", 8333),
                ("24.96.59.158", 8333),
                ("24.109.211.59", 8333),
                ("24.116.126.187", 8333),
            ]
        default: []
        }
    }

    /// The network's consensus rules.
    public var consensusParams: ConsensusParams {
        switch self {
        case .mainnet: .mainnet
        //case .testnet3: testnet3
        case .testnet: .testnet
        case .regtest: .regtest
        case .signet(let challenge): .signet(challenge: challenge)
        }
    }
}
