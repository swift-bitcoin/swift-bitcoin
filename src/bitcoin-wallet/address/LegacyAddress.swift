import Crypto

public import struct BitcoinBase.Script
public import struct BitcoinCrypto.Base58Decoder // Internal
public import struct BitcoinCrypto.Base58Encoder // Internal
public import struct BitcoinCrypto.Hash160 // Internal
public import struct BitcoinCrypto.PublicKey
public import struct BitcoinCrypto.SecretKey

/// Legacy – i.e. base signature version – Bitcoin address.
public struct LegacyAddress: AddressProtocol {
    public let isMainnet: Bool
    public let isScript: Bool
    public let hash: [UInt8]

    public init(_ secretKey: SecretKey, mainnet: Bool = true) {
        self.init(secretKey.pubkey, mainnet: mainnet)
    }

    public init(_ pubkey: PublicKey, mainnet: Bool = true) {
        isMainnet = mainnet
        isScript = false
        hash = [UInt8](Hash160.hash(data: pubkey.data))
    }

    public init(_ script: Script, mainnet: Bool = true) {
        isMainnet = mainnet
        isScript = true
        hash = [UInt8](Hash160.hash(data: script.data))
    }

    /// Creates an address from its parts: the 20-byte hash it encodes and whether it represents a script hash (BIP13) or a public key hash.
    public init(hash: [UInt8], isScript: Bool, mainnet: Bool = true) {
        self.isMainnet = mainnet
        self.isScript = isScript
        self.hash = hash
    }

    public init?(_ address: String) {
        // Decode P2PKH address
        guard let data = Base58Decoder().decode(address),
            let versionByte = data.first,
            versionByte == base58VersionMain || versionByte == base58VersionTest
                || versionByte == base58VersionScriptMain || versionByte == base58VersionScriptTest
        else { return nil }
        isMainnet = versionByte == base58VersionMain || versionByte == base58VersionScriptMain
        isScript = versionByte == base58VersionScriptMain || versionByte == base58VersionScriptTest
        hash = Array(data.dropFirst())
    }

    public var description: String {
        var data = [UInt8]()
        if isScript {
            data.append(isMainnet ? base58VersionScriptMain : base58VersionScriptTest)
        } else {
            data.append(isMainnet ? base58VersionMain : base58VersionTest)
        }
        data.append(contentsOf: hash)
        let encoded = Base58Encoder().encode(data)
        // let decoded = Base58Decoder().decode(encoded); precondition(decoded == data)
        return encoded
    }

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
