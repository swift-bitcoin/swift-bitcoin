/// The network an address or descriptor is for, which decides its prefix.
public enum WalletNetwork: String, CaseIterable, Sendable {
    /// The main Bitcoin network: `bc` addresses.
    case mainnet
    /// The test networks (testnet3, testnet4): `tb` addresses.
    case testnet
    /// A local regression test network: `bcrt` addresses.
    case regtest
    /// The signet test network, which shares testnet's `tb` addresses.
    case signet

    /// Bech32 human readable part (prefix).
    var bech32HRP: String {
        switch self {
        case .mainnet: "bc"
        case .testnet, .signet: "tb"
        case .regtest: "bcrt"
        }
    }
}
