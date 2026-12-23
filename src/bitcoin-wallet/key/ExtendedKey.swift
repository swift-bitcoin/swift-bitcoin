import Crypto

package import struct BinaryParsing.ParserSpan
public import struct BitcoinCrypto.Base58Decoder // Internal
public import struct BitcoinCrypto.Base58Encoder // Internal
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter
public import struct BitcoinCrypto.HMAC // Internal
public import struct BitcoinCrypto.PublicKey
public import struct BitcoinCrypto.SHA512 // Internal
public import struct BitcoinCrypto.SecretKey

/// A BIP32 extended key whether it be a private master key, extended private key or an extended public key.
public struct ExtendedKey: Equatable, Hashable, Sendable {
    public let isMainnet: Bool
    public let secretKey: SecretKey?
    public let pubkey: PublicKey?
    public let chaincode: [UInt8]
    public let parentFingerprint: Fingerprint
    public let depth: Int
    public let keyIndex: Int

    public init(seed: [UInt8], mainnet: Bool = true, derivation: DerivationPath) throws {
        let key = try Self(seed: seed, mainnet: mainnet)
        self = key.derive(derivation)
    }

    public init(seed: [UInt8], mainnet: Bool = true) throws {
        try self.init(seed: seed.span, mainnet: mainnet)
    }

    public init(seed: Span<UInt8>, mainnet: Bool = true) throws {
        guard seed.count >= 16, seed.count <= 64 else {
            throw Error.invalidSeed
        }
        var hmac = HMAC<SHA512>(key: .init(data: Array("Bitcoin seed".utf8)))
        hmac.update(data: [UInt8](seed.bytes))
        let result = [UInt8](hmac.finalize())
        let secretKeyData = result.prefix(32)
        let chaincode = Array(result.dropFirst(32))
        guard let secretKey = SecretKey(Array(secretKeyData)) else {
            throw Error.invalidSeed
        }
        try self.init(
            secretKey: secretKey, chaincode: chaincode, parentFingerprint: .zero, depth: 0, keyIndex: 0,
            mainnet: mainnet)
    }

    fileprivate init(
        secretKey: SecretKey? = nil, pubkey: PublicKey? = nil, chaincode: [UInt8], parentFingerprint: Fingerprint,
        depth: Int,
        keyIndex: Int, mainnet: Bool
    ) throws(Error) {
        guard secretKey == nil && pubkey != nil || (secretKey != nil && pubkey == nil) else {
            preconditionFailure()
        }
        guard depth != 0 || parentFingerprint == .zero else {
            throw Error.zeroDepthNonZeroFingerprint
        }
        guard depth != 0 || keyIndex == 0 else {
            throw Error.zeroDepthNonZeroIndex
        }
        self.isMainnet = mainnet
        self.secretKey = secretKey
        self.pubkey = pubkey
        self.chaincode = chaincode
        self.parentFingerprint = parentFingerprint
        self.depth = depth
        self.keyIndex = keyIndex
    }

    public init(_ serialized: String) throws {
        guard let data = Base58Decoder().decode(serialized) else {
            throw Error.invalidEncoding
        }
        try self.init(data)
    }

    public var hasSecretKey: Bool {
        if secretKey != nil && pubkey == nil {
            true
        } else if secretKey == nil && pubkey != nil {
            false
        } else {
            fatalError()
        }
    }

    public var serialized: String {
        Base58Encoder().encode(data)
    }

    private func derive(_ keyIndex: Int) -> Self {
        let depth = depth + 1
        let pubkey =
            if let secretKey {
                PublicKey(secretKey)
            } else if let pubkey {
                pubkey
            } else {
                fatalError()
            }

        // assert(IsValid());
        // assert(IsCompressed());
        var hmac = HMAC<SHA512>(key: .init(data: chaincode))
        if keyIndex >> 31 == 0 {
            // Unhardened derivation
            hmac.update(data: pubkey.data)
        } else if let secretKey {
            // Hardened derivation
            hmac.update(data: [0x00])
            hmac.update(data: secretKey.data)
        } else {
            preconditionFailure()
        }
        let keyIndexData = withUnsafeBytes(of: UInt32(keyIndex).bigEndian) { unsafe Array($0) }
        hmac.update(data: keyIndexData)
        let hmacResult = [UInt8](hmac.finalize())
        let chaincode = Array(hmacResult.dropFirst(32))
        let tweak = Array(hmacResult.prefix(32))
        // BIP32: a tweak at or above the curve order, or one that gives the zero key or the point at infinity, makes
        // the index invalid and derivation skips to the next one. The chance is below 1 in 2^127.
        // TODO: Skip the index instead (wallet API pass).
        let newSecretKey: SecretKey? =
            if let secretKey {
                secretKey.tweak(tweak)
            } else { nil }
        if secretKey != nil && newSecretKey == nil {
            preconditionFailure("BIP32 derivation produced an invalid key at index \(keyIndex)")
        }

        let newPubkey: PublicKey? =
            if let pubkey = self.pubkey {
                pubkey.tweak(tweak)
            } else { nil }
        if self.pubkey != nil && newPubkey == nil {
            preconditionFailure("BIP32 derivation produced an invalid key at index \(keyIndex)")
        }

        guard
            let ret = try? Self(
                secretKey: newSecretKey, pubkey: newPubkey, chaincode: chaincode, parentFingerprint: pubkey.fingerprint,
                depth: depth, keyIndex: keyIndex, mainnet: isMainnet)
        else {
            preconditionFailure()
        }
        return ret
    }

    /// Derives either a child private key from a parent private key, or a child public key form a parent public key.
    ///
    /// Part of  BIP32 implementation.
    ///
    /// - Parameters:
    ///   - child: The child index.
    ///   - harden: Whether to apply hardened derivation. Only applicable to private keys.
    /// - Returns: The derived child key.
    public func derive(child: Int, harden: Bool = false) -> Self {
        precondition(!harden || hasSecretKey)
        precondition(!harden || child < (1 << 31))
        let keyIndex = harden ? (1 << 31) + child : child
        return derive(keyIndex)
    }

    package func derive(_ derivation: DerivationPath) -> Self {
        var key = self
        for i in derivation.indices {
            key = key.derive(i)
        }
        return key
    }

    /// Turns a private key into a public key removing its ability to produce signatures.
    public var neutered: Self {
        guard let secretKey else { preconditionFailure() }
        let pubkey = PublicKey(secretKey)
        guard
            let ret = try? Self(
                secretKey: nil, pubkey: pubkey, chaincode: chaincode, parentFingerprint: parentFingerprint,
                depth: depth, keyIndex: keyIndex, mainnet: isMainnet)
        else {
            preconditionFailure()
        }
        return ret
    }

    /// The BIP32 fingerprint of this key — the first 32 bits of the hash of its public key.
    public var fingerprint: Fingerprint {
        if let secretKey {
            PublicKey(secretKey).fingerprint
        } else if let pubkey {
            pubkey.fingerprint
        } else {
            preconditionFailure()
        }
    }
}

/// Error
extension ExtendedKey {
    public enum Error: Swift.Error, Equatable {
        case invalidEncoding, wrongDataLength, unknownNetwork, invalidPrivateKeyLength, invalidSecretKey,
            invalidPublicKeyEncoding, invalidPublicKey, zeroDepthNonZeroFingerprint, zeroDepthNonZeroIndex, invalidSeed,
            binaryDecodingError
    }
}

extension ExtendedKey: BinaryCodable {
    package enum BinaryFormat {
        case versionOnly
    }

    package init(parsing input: inout ParserSpan, format: BinaryFormat?) throws(Error) {
        guard format == nil else {
            preconditionFailure("Cannot decode an extended key from only a version.")
        }

        let version: UInt32
        do {
            version = try .init(parsingLittleEndian: &input)
        } catch {
            throw .binaryDecodingError
        }

        guard
            version == mainHDKeyVersionPrivate || version == mainHDKeyVersionPublic
                || version == testHDKeyVersionPrivate || version == testHDKeyVersionPublic
        else {
            throw Error.unknownNetwork
        }
        let isMainnet = version == mainHDKeyVersionPrivate || version == mainHDKeyVersionPublic
        let isPrivate = version == mainHDKeyVersionPrivate || version == testHDKeyVersionPrivate

        let depth: Int
        let parentFingerprint: Fingerprint
        let keyIndex: Int
        let chaincode: [UInt8]
        do {
            depth = Int(try UInt8(parsing: &input))
            parentFingerprint = try Fingerprint(parsing: &input)
            keyIndex = Int(try UInt32(parsingBigEndian: &input))
            chaincode = try [UInt8](parsing: &input, byteCount: 32)
        } catch {
            throw .binaryDecodingError
        }

        var secretKey = SecretKey?.none
        var pubkey = PublicKey?.none
        if isPrivate {
            let len: UInt8
            do {
                len = try UInt8(parsing: &input)
            } catch {
                throw .binaryDecodingError
            }
            guard len == 0 else {
                throw Error.invalidPrivateKeyLength
            }

            let secretKeyData: [UInt8]
            do {
                secretKeyData = try [UInt8](parsing: &input, byteCount: SecretKey.keyLength)
            } catch {
                throw .binaryDecodingError
            }
            guard let parsedSecretKey = SecretKey(secretKeyData) else {
                throw Error.invalidSecretKey
            }
            secretKey = parsedSecretKey
        } else {
            let pubkeyData: [UInt8]
            do {
                pubkeyData = try [UInt8](parsing: &input, byteCount: PublicKey.compressedLength)
            } catch {
                throw .binaryDecodingError
            }
            guard let parsedPubkey = PublicKey(pubkeyData, skipCheck: true) else {
                throw Error.invalidPublicKeyEncoding
            }
            guard parsedPubkey.check() else {
                throw Error.invalidPublicKey
            }
            pubkey = parsedPubkey
        }
        try self.init(
            secretKey: secretKey, pubkey: pubkey, chaincode: chaincode, parentFingerprint: parentFingerprint,
            depth: depth, keyIndex: keyIndex, mainnet: isMainnet)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: BinaryFormat?) {
        switch format {
        case nil:
            counter.countSize(78)
        case .versionOnly:
            counter.count(UInt32.self)
        }
    }

    package func encode(into out: inout OutputRawSpan, format: BinaryFormat?) throws {
        let version =
            if hasSecretKey {
                isMainnet ? mainHDKeyVersionPrivate : testHDKeyVersionPrivate
            } else {
                isMainnet ? mainHDKeyVersionPublic : testHDKeyVersionPublic
            }
        out.append(version, as: UInt32.self, .littleEndian)
        guard format != .versionOnly else {
            return
        }

        out.append(UInt8(depth))
        parentFingerprint.encode(into: &out)
        out.append(UInt32(keyIndex), as: UInt32.self, .bigEndian)
        out.append(contentsOf: chaincode)
        if let secretKey {
            out.append(0)
            out.append(contentsOf: secretKey.data)
        } else if let pubkey {
            out.append(contentsOf: pubkey.data)
        } else {
            fatalError()
        }
    }
}

private let mainHDKeyVersionPrivate = UInt32(0xe4ad_8804) // LE: 0x0488ade4
private let mainHDKeyVersionPublic = UInt32(0x1eb2_8804) // LE: 0x0488b21e
private let testHDKeyVersionPrivate = UInt32(0x9483_3504) // LE: 0x04358394
private let testHDKeyVersionPublic = UInt32(0xcf87_3504) // LE: 0x043587cf
