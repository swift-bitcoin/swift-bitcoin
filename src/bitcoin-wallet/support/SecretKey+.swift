import Foundation

public import struct BitcoinCrypto.Base58Decoder // Internal
public import struct BitcoinCrypto.Base58Encoder // Internal
public import struct BitcoinCrypto.PublicKey // Internal
public import struct BitcoinCrypto.SecretKey

extension SecretKey {
    public struct WIFMetadata {
        public let isMainnet: Bool
        public let compressedPubkeys: Bool
    }

    public init?(wif: String) {
        var metadata = WIFMetadata?.none
        self.init(wif: wif, metadata: &metadata)
    }

    public init?(wif: String, metadata: inout WIFMetadata?) {
        precondition(metadata == nil)

        guard var secretKeyData = Base58Decoder().decode(wif) else {
            // TODO-075: Throw typed wallet error for malformed secret key
            return nil
        }

        guard let versionByte = secretKeyData.first,
            versionByte == Self.base58VersionMain || versionByte == Self.base58VersionTest
        else {
            // throw invalidBase58VersionByte
            return nil
        }
        secretKeyData.removeFirst()
        let isMainnet = versionByte == Self.base58VersionMain

        let compressedPubkeys: Bool
        if secretKeyData.count == PublicKey.compressedLength, let last = secretKeyData.popLast() {
            guard last == 0x01 else {
                // throw WalletError.invalidSecretKeyEncoding
                return nil
            }
            compressedPubkeys = true
        } else {
            guard secretKeyData.count == SecretKey.keyLength else {
                // throw WalletError.invalidSecretKeyEncoding
                return nil
            }
            compressedPubkeys = false
        }
        metadata = .init(isMainnet: isMainnet, compressedPubkeys: compressedPubkeys)
        self.init(secretKeyData)
    }

    public func toWIF(compressedPubkeys: Bool = true, mainnet: Bool = true) -> String {
        var data = [UInt8]()
        data.append(mainnet ? Self.base58VersionMain : Self.base58VersionTest)
        data.append(contentsOf: self.data)
        if compressedPubkeys {
            data.append(0x01)
        }
        return Base58Encoder().encode(data)
    }

    /// For use when WIF encoding/decoding secret keys.
    private static let base58VersionMain = UInt8(0x80) // 128, mainnet
    private static let base58VersionTest = UInt8(0xef) // 239, testnet, regtest
}
