import Crypto

public import struct BitcoinBase.Script
public import enum BitcoinCrypto.Base58 // Internal
public import struct BitcoinCrypto.Hash160 // Internal
public import struct BitcoinCrypto.PublicKey
public import struct BitcoinCrypto.SecretKey

/// A legacy Base58Check address: pay to public key hash (P2PKH, `1…`) or pay to script hash (P2SH, `3…`, BIP13).
///
/// Its version byte only tells mainnet from the test networks: testnet, signet and regtest addresses are the same,
/// starting with `m` or `n` (P2PKH) and `2` (P2SH).
public struct LegacyAddress: AddressProtocol {
    /// Whether the address is for mainnet; otherwise it's for any of the test networks.
    public let isMainnet: Bool

    /// Whether the address pays to a script hash (P2SH) rather than a public key hash (P2PKH).
    public let isScript: Bool

    /// The 20-byte HASH160 of the public key or script.
    public let hash: [UInt8]

    /// The network of the address: ``WalletNetwork/mainnet``, or ``WalletNetwork/testnet`` for any of the test
    /// networks.
    public var network: WalletNetwork { isMainnet ? .mainnet : .testnet }

    /// The P2PKH address of a secret key's compressed public key.
    public init(_ secretKey: SecretKey, network: WalletNetwork = .mainnet) {
        self.init(secretKey.publicKey, network: network)
    }

    /// The P2PKH address of a public key, in the encoding it has (compressed or uncompressed).
    public init(_ publicKey: PublicKey, network: WalletNetwork = .mainnet) {
        self.init(hash: [UInt8](Hash160.hash(data: publicKey.data)), isScript: false, network: network)
    }

    /// The P2SH address of a redeem script.
    public init(_ script: Script, network: WalletNetwork = .mainnet) {
        self.init(hash: [UInt8](Hash160.hash(data: script.data)), isScript: true, network: network)
    }

    /// Creates an address from its parts: the 20-byte hash it encodes and whether it represents a script hash (BIP13) or a public key hash.
    public init(hash: [UInt8], isScript: Bool, network: WalletNetwork = .mainnet) {
        self.isMainnet = network == .mainnet
        self.isScript = isScript
        self.hash = hash
    }

    /// Decodes a P2PKH or P2SH address, for any network, or returns `nil` if the text isn't one.
    public init?(_ address: String) {
        // Decode P2PKH address
        guard let data = try? Base58.decode(address),
            let versionByte = data.first,
            versionByte == base58VersionMain || versionByte == base58VersionTest
                || versionByte == base58VersionScriptMain || versionByte == base58VersionScriptTest
        else { return nil }
        isMainnet = versionByte == base58VersionMain || versionByte == base58VersionScriptMain
        isScript = versionByte == base58VersionScriptMain || versionByte == base58VersionScriptTest
        hash = Array(data.dropFirst())
        guard hash.count == Hash160.Digest.byteCount else { return nil }
    }

    /// The address text.
    public var description: String {
        var data = [UInt8]()
        if isScript {
            data.append(isMainnet ? base58VersionScriptMain : base58VersionScriptTest)
        } else {
            data.append(isMainnet ? base58VersionMain : base58VersionTest)
        }
        data.append(contentsOf: hash)
        let encoded = Base58.encode(data)
        // let decoded = (try? Base58.decode(encoded)); precondition(decoded == data)
        return encoded
    }

    /// The output script: P2PKH or P2SH.
    public var script: Script {
        if isScript {
            .payToScriptHash(hash)
        } else {
            .payToPubkeyHash(hash)
        }
    }
}

/// Base58-check version for encoding public keys into addresses.
private let base58VersionMain = UInt8(0x00)
private let base58VersionTest = UInt8(0x6f) // 111

/// BIP13: Base58-check version for encoding scripts into addresses.
private let base58VersionScriptMain = UInt8(0x05)
private let base58VersionScriptTest = UInt8(0xc4) // 196
