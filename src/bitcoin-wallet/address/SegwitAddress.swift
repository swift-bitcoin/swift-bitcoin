import Crypto

public import struct BitcoinBase.Script
public import struct BitcoinCrypto.Hash160 // Internal
public import struct BitcoinCrypto.PublicKey
public import struct BitcoinCrypto.RIPEMD160 // Internal
public import struct BitcoinCrypto.SecretKey

/// A segwit version 0 Bech32 address (BIP173): pay to witness public key hash (P2WPKH, `bc1q…` with 20 bytes) or
/// pay to witness script hash (P2WSH, `bc1q…` with 32 bytes).
public struct SegwitAddress: AddressProtocol {
    /// Decodes a version 0 address, for any network, or returns `nil` if the text isn't one.
    ///
    /// Testnet and signet addresses share the `tb` prefix and decode as ``WalletNetwork/testnet``.
    public init?(_ address: String) {
        walletLoop: for network in WalletNetwork.allCases {
            var version: Int
            var hash: [UInt8]
            do {
                (version, hash) = try SegwitAddressDecoder(hrp: network.bech32HRP).decode(address)
                self.network = network
                guard version == 0, hash.count == Hash160.Digest.byteCount || hash.count == SHA256.Digest.byteCount
                else {
                    return nil
                }
                self.hash = hash
                return
            } catch SegwitAddressDecoder.Error.hrpMismatch(_, _) {
                continue walletLoop
            } catch {
                break walletLoop
            }
        }
        return nil
    }

    /// The network, from the address's human-readable prefix.
    public let network: WalletNetwork

    /// The witness program: the 20-byte HASH160 of a public key, or the 32-byte SHA-256 of a witness script.
    public let hash: [UInt8]

    /// The P2WPKH address of a secret key's compressed public key.
    public init(_ secretKey: SecretKey, network: WalletNetwork = .mainnet) {
        self.init(secretKey.publicKey, network: network)
    }

    /// The P2WPKH address of a public key, which segwit requires to be compressed.
    public init(_ publicKey: PublicKey, network: WalletNetwork = .mainnet) {
        self.network = network
        hash = [UInt8](Hash160.hash(data: publicKey.data))
    }

    /// The P2WSH address of a witness script.
    public init(_ script: Script, network: WalletNetwork = .mainnet) {
        self.network = network
        hash = [UInt8](SHA256.hash(data: script.data))
    }

    /// The address text.
    public var description: String {
        try! SegwitAddressEncoder(hrp: network.bech32HRP, version: 0).encode(hash)
    }

    /// The output script: P2WPKH or P2WSH.
    public var script: Script {
        if hash.count == RIPEMD160.Digest.byteCount {
            .payToWitnessPubkeyHash(hash)
        } else {
            .payToWitnessScriptHash(hash)
        }
    }
}
