public import struct BitcoinBase.Script

/// An address of any kind, for when it isn't known in advance, such as one a user enters.
///
/// ```swift
/// guard let address = Address(text) else { … }
/// let output = address.out(50_000)
/// ```
public enum Address: AddressProtocol {
    /// A P2PKH or P2SH address.
    case legacy(LegacyAddress)
    /// A P2WPKH or P2WSH address.
    case segwit(SegwitAddress)
    /// A P2TR address.
    case taproot(TaprootAddress)

    /// Decodes an address of any kind and network, or returns `nil` if the text isn't one.
    public init?(_ address: String) {
        if let a = LegacyAddress(address) {
            self = .legacy(a)
        } else if let a = SegwitAddress(address) {
            self = .segwit(a)
        } else if let a = TaprootAddress(address) {
            self = .taproot(a)
        } else {
            return nil
        }
    }

    /// The output script.
    public var script: Script {
        let address: any AddressProtocol =
            switch self {
            case .legacy(let a): a
            case .segwit(let a): a
            case .taproot(let a): a
            }
        return address.script
    }

    /// The address text.
    public var description: String {
        let address: any AddressProtocol =
            switch self {
            case .legacy(let a): a
            case .segwit(let a): a
            case .taproot(let a): a
            }
        return address.description
    }

    /// The network of the address; for a legacy address, ``WalletNetwork/testnet`` stands for every test network.
    public var network: WalletNetwork {
        switch self {
        case .legacy(let a): a.network
        case .segwit(let a): a.network
        case .taproot(let a): a.network
        }
    }
}
