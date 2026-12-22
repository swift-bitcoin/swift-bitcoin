import Foundation

public import struct BitcoinBase.Script
public import enum BitcoinBase.TapscriptTree // Internal
public import struct BitcoinCrypto.PublicKey
public import struct BitcoinCrypto.SecretKey

/// Witness version 1 or higher Bitcoin address.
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

    public init(_ secretKey: SecretKey, scripts: [Script] = [], network: WalletNetwork = .mainnet) {
        self.init(secretKey.taprootInternalKey, scripts: scripts, network: network)
    }

    public init(_ internalKey: PublicKey, scripts: [Script] = [], network: WalletNetwork = .mainnet) {
        precondition(scripts.count <= 8)
        precondition(internalKey.hasEvenY)
        self.network = network
        if scripts.isEmpty {
            outputKey = internalKey.taprootOutputKey().xOnlyNormalized!
            return
        }
        let scriptTree = TapscriptTree(scripts.map(\.data), leafVersion: 192)
        outputKey = internalKey.taprootOutputKey(scriptTree).xOnlyNormalized!
    }

    public let network: WalletNetwork
    public let outputKey: PublicKey

    public var description: String {
        try! SegwitAddressEncoder(hrp: network.bech32HRP, version: 1).encode(Array(outputKey.xOnlyData))
    }

    public var script: Script {
        .payToTaproot(outputKey)
    }
}
