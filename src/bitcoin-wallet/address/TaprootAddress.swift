import Foundation

public import struct BitcoinBase.Script
public import enum BitcoinBase.TapscriptTree // Internal
public import struct BitcoinCrypto.PublicKey
public import struct BitcoinCrypto.SecretKey

/// A taproot Bech32m address (BIP350, BIP341): pay to taproot (P2TR, `bc1p…`), whose witness program is the x-only
/// output key.
public struct TaprootAddress: AddressProtocol {
    /// Parses a bech32m address of witness version 1 or higher, for any network.
    ///
    /// Returns `nil` unless the address decodes and its witness program is an x-only public key on the curve. An
    /// output to a program that isn't on the curve could never be spent, though Bitcoin Core accepts the address.
    public init?(_ address: String) {
        walletLoop: for network in WalletNetwork.allCases {
            var version: Int
            var program: [UInt8]
            do {
                (version, program) = try SegwitAddressDecoder(hrp: network.bech32HRP).decode(address)
                self.network = network
                guard version > 0, let outputKey = PublicKey(xOnly: program) else {
                    return nil
                }
                self.outputKey = outputKey
                return
            } catch SegwitAddressDecoder.Error.hrpMismatch(_, _) {
                continue walletLoop
            } catch {
                break walletLoop
            }
        }
        return nil
    }

    /// The address of a secret key's x-only public key as the internal key, with an optional script tree.
    ///
    /// - Parameters:
    ///   - secretKey: The secret key whose public key is the internal key.
    ///   - scripts: The scripts of the tree's leaves, or none for a key-path-only output.
    ///   - network: The network.
    public init(_ secretKey: SecretKey, scripts: [Script] = [], network: WalletNetwork = .mainnet) {
        self.init(secretKey.xOnlyPublicKey, scripts: scripts, network: network)
    }

    /// The address of an internal key, of which only the X coordinate counts, with an optional script tree.
    ///
    /// - Parameters:
    ///   - internalKey: The internal key.
    ///   - scripts: The scripts of the tree's leaves, or none for a key-path-only output.
    ///   - network: The network.
    public init(_ internalKey: PublicKey, scripts: [Script] = [], network: WalletNetwork = .mainnet) {
        // Only the internal key's X coordinate counts, and a tree takes any number of scripts.
        self.network = network
        outputKey = internalKey.taprootOutputKey(TapscriptTree(scripts)).xOnlyNormalized!
    }

    /// The address of an x-only output key.
    package init(outputKey: PublicKey, network: WalletNetwork) {
        self.outputKey = outputKey
        self.network = network
    }

    /// The network, from the address's human-readable prefix.
    public let network: WalletNetwork

    /// The x-only output key: the internal key tweaked with the script tree's merkle root.
    public let outputKey: PublicKey

    /// The address text.
    public var description: String {
        try! SegwitAddressEncoder(hrp: network.bech32HRP, version: 1).encode(Array(outputKey.xOnlyData))
    }

    /// The output script: P2TR.
    public var script: Script {
        .payToTaproot(outputKey)
    }
}
