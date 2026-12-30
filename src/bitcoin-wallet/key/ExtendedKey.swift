import Crypto

package import struct BinaryParsing.ParserSpan
public import enum BitcoinCrypto.Base58 // Internal
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter
public import struct BitcoinCrypto.HMAC // Internal
public import struct BitcoinCrypto.PublicKey
public import struct BitcoinCrypto.SHA512 // Internal
public import struct BitcoinCrypto.SecretKey

/// Why an extended key couldn't be created, decoded or derived.
public enum ExtendedKeyError: Error, Equatable, Sendable {
    /// The text isn't valid Base58Check.
    case invalidEncoding
    /// The version bytes aren't those of a mainnet or testnet extended key.
    case unknownNetwork
    /// The private key data doesn't start with a zero byte.
    case invalidPrivateKeyLength
    /// The private key is zero or not below the curve order.
    case invalidSecretKey
    /// The public key data isn't a compressed public key.
    case invalidPublicKeyEncoding
    /// The public key isn't a point on the curve.
    case invalidPublicKey
    /// A master key (depth 0) with a parent fingerprint other than zero.
    case zeroDepthNonZeroFingerprint
    /// A master key (depth 0) with a child index other than zero.
    case zeroDepthNonZeroIndex
    /// The seed isn't 16 to 64 bytes long, or gives an invalid master key.
    case invalidSeed
    /// The data is too short or too long for an extended key.
    case binaryDecodingError
    /// Hardened derivation from an extended public key: it needs the private key.
    case hardenedDerivationNeedsSecretKey
    /// The child at this index is invalid, which happens with a probability below 1 in 2¹²⁷ (BIP32): use the next
    /// index instead.
    case invalidChild
}

/// A BIP32 extended key: a private or public key with the chain code needed to derive its children.
///
/// A master key comes from a seed, such as a ``MnemonicPhrase``'s. Its text form is the Base58Check `xprv…` or
/// `xpub…` (`tprv…` and `tpub…` for testnet):
///
/// ```swift
/// let master = try ExtendedKey(seed: try MnemonicPhrase(words).seed())
/// let account = try master.derived(at: 84, hardened: true).derived(at: 0, hardened: true)
/// let accountXpub = account.neutered.serialized
/// ```
public struct ExtendedKey: Hashable, Sendable {
    /// Whether the key is for mainnet; otherwise it's for testnet, signet or regtest, which share their version
    /// bytes.
    public let isMainnet: Bool

    /// The private key, for an extended private key.
    public let secretKey: SecretKey?

    /// The public key; for an extended private key, the private key's.
    public let publicKey: PublicKey

    /// The 32-byte chain code, which together with the key derives the children.
    public let chainCode: [UInt8]

    /// The fingerprint of the parent key; ``Fingerprint/zero`` for a master key.
    public let parentFingerprint: Fingerprint

    /// The number of derivations from the master key: 0 for the master key itself.
    public let depth: Int

    /// The index this key was derived at from its parent, with the hardened bit (2³¹) set for a hardened child; 0
    /// for a master key. The raw index spans the full `UInt32` range, so it's stored in 32 bits whatever the
    /// platform's `Int` width.
    public let index: UInt32

    /// Whether this is an extended private key, which can sign and derive hardened children.
    public var isPrivate: Bool { secretKey != nil }

    /// Creates the master key of a seed (BIP32).
    ///
    /// - Parameters:
    ///   - seed: The seed, 16 to 64 bytes long, such as a ``MnemonicPhrase``'s.
    ///   - mainnet: Whether the key is for mainnet.
    /// - Throws: ``ExtendedKeyError/invalidSeed`` for a seed of another length, or one that gives an invalid key.
    public init(seed: [UInt8], mainnet: Bool = true) throws(ExtendedKeyError) {
        try self.init(seed: seed.span, mainnet: mainnet)
    }

    package init(seed: Span<UInt8>, mainnet: Bool = true) throws(ExtendedKeyError) {
        guard seed.count >= 16, seed.count <= 64 else {
            throw .invalidSeed
        }
        var hmac = HMAC<SHA512>(key: .init(data: Array("Bitcoin seed".utf8)))
        hmac.update(data: [UInt8](seed.bytes))
        let result = [UInt8](hmac.finalize())
        let secretKeyData = result.prefix(32)
        let chainCode = Array(result.dropFirst(32))
        guard let secretKey = SecretKey(Array(secretKeyData)) else {
            throw .invalidSeed
        }
        self.init(
            secretKey: secretKey, publicKey: secretKey.publicKey, chainCode: chainCode, parentFingerprint: .zero,
            depth: 0, index: 0, mainnet: mainnet)
    }

    private init(
        secretKey: SecretKey?, publicKey: PublicKey, chainCode: [UInt8], parentFingerprint: Fingerprint, depth: Int,
        index: UInt32, mainnet: Bool
    ) {
        self.isMainnet = mainnet
        self.secretKey = secretKey
        self.publicKey = publicKey
        self.chainCode = chainCode
        self.parentFingerprint = parentFingerprint
        self.depth = depth
        self.index = index
    }

    /// Decodes an extended key from its text form, such as `xprv…` or `tpub…`.
    ///
    /// - Throws: ``ExtendedKeyError``, for text that isn't Base58Check or doesn't hold a valid extended key.
    public init(_ serialized: String) throws(ExtendedKeyError) {
        guard let data = try? Base58.decode(serialized) else {
            throw .invalidEncoding
        }
        do {
            try self.init(data)
        } catch let error as ExtendedKeyError {
            throw error
        } catch {
            throw .binaryDecodingError
        }
    }

    /// The key's text form: `xprv…` or `xpub…` for mainnet, `tprv…` or `tpub…` otherwise.
    ///
    /// For an extended private key, this is secret: share ``neutered``'s instead.
    public var serialized: String {
        Base58.encode(data)
    }

    /// The hardened bit (2³¹) of a raw child index. A `UInt32` constant: `1 << 31` as an `Int` doesn't fit the
    /// 32-bit `Int` of platforms such as wasm32.
    private static let hardenedBit: UInt32 = 0x8000_0000

    /// Whether `index` is a valid unhardened child index (`0 ≤ index < 2³¹`), checked through `UInt32` so the
    /// bound holds on 32-bit platforms too.
    private static func isUnhardened(_ index: Int) -> Bool {
        guard let raw = UInt32(exactly: index) else { return false }
        return raw < hardenedBit
    }

    /// The child at `rawIndex`, with the hardened bit set for a hardened child: the full `UInt32` range.
    private func derived(_ rawIndex: UInt32) throws(ExtendedKeyError) -> Self {
        var hmac = HMAC<SHA512>(key: .init(data: chainCode))
        if rawIndex & Self.hardenedBit == 0 {
            hmac.update(data: publicKey.data)
        } else if let secretKey {
            hmac.update(data: [0x00])
            hmac.update(data: secretKey.data)
        } else {
            throw .hardenedDerivationNeedsSecretKey
        }
        let indexData = withUnsafeBytes(of: rawIndex.bigEndian) { unsafe Array($0) }
        hmac.update(data: indexData)
        let hmacResult = [UInt8](hmac.finalize())
        let chainCode = Array(hmacResult.dropFirst(32))
        let tweak = Array(hmacResult.prefix(32))
        // BIP32: a tweak at or above the curve order, or one that gives the zero key or the point at infinity, makes
        // the index invalid.
        let childSecretKey: SecretKey?
        let childPublicKey: PublicKey
        if let secretKey {
            guard let tweaked = secretKey.tweaked(by: tweak) else { throw .invalidChild }
            childSecretKey = tweaked
            childPublicKey = tweaked.publicKey
        } else {
            guard let tweaked = publicKey.tweaked(by: tweak) else { throw .invalidChild }
            childSecretKey = nil
            childPublicKey = tweaked
        }
        return Self(
            secretKey: childSecretKey, publicKey: childPublicKey, chainCode: chainCode,
            parentFingerprint: fingerprint, depth: depth + 1, index: rawIndex, mainnet: isMainnet)
    }

    /// The child key at `index` (BIP32): a private key's child is a private key, a public key's a public key.
    ///
    /// - Parameters:
    ///   - index: The child's index, below 2³¹.
    ///   - hardened: Whether to derive the hardened child, which only a private key can.
    /// - Throws: ``ExtendedKeyError/hardenedDerivationNeedsSecretKey`` for a hardened child of a public key, and
    ///   ``ExtendedKeyError/invalidChild`` in the extremely unlikely case that the child at `index` is invalid.
    /// - Precondition: `0 ≤ index < 2³¹`.
    public func derived(at index: Int, hardened: Bool = false) throws(ExtendedKeyError) -> Self {
        precondition(Self.isUnhardened(index))
        let rawIndex = UInt32(index) // Safe: validated unhardened above.
        return try derived(hardened ? rawIndex | Self.hardenedBit : rawIndex)
    }

    /// The key at the end of `path`'s indices, from this key; its fingerprint isn't checked.
    package func derived(_ path: DerivationPath) throws(ExtendedKeyError) -> Self {
        var key = self
        for i in path.indices {
            key = try key.derived(i)
        }
        return key
    }

    /// The extended public key of this key, which derives the same unhardened children but can't sign; the key
    /// itself if it's already public.
    public var neutered: Self {
        guard secretKey != nil else { return self }
        return Self(
            secretKey: nil, publicKey: publicKey, chainCode: chainCode, parentFingerprint: parentFingerprint,
            depth: depth, index: index, mainnet: isMainnet)
    }

    /// The BIP32 fingerprint of this key: the first 4 bytes of the HASH160 of its public key.
    public var fingerprint: Fingerprint { publicKey.fingerprint }
}

extension ExtendedKey: BinaryCodable {
    package enum BinaryFormat {
        case versionOnly
    }

    package init(parsing input: inout ParserSpan, format: BinaryFormat?) throws(ExtendedKeyError) {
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
            throw .unknownNetwork
        }
        let isMainnet = version == mainHDKeyVersionPrivate || version == mainHDKeyVersionPublic
        let isPrivate = version == mainHDKeyVersionPrivate || version == testHDKeyVersionPrivate

        let depth: Int
        let parentFingerprint: Fingerprint
        let index: UInt32
        let chainCode: [UInt8]
        do {
            depth = Int(try UInt8(parsing: &input))
            parentFingerprint = try Fingerprint(parsing: &input)
            index = try UInt32(parsingBigEndian: &input)
            chainCode = try [UInt8](parsing: &input, byteCount: 32)
        } catch {
            throw .binaryDecodingError
        }

        let secretKey: SecretKey?
        let publicKey: PublicKey
        if isPrivate {
            let len: UInt8
            do {
                len = try UInt8(parsing: &input)
            } catch {
                throw .binaryDecodingError
            }
            guard len == 0 else {
                throw .invalidPrivateKeyLength
            }

            let secretKeyData: [UInt8]
            do {
                secretKeyData = try [UInt8](parsing: &input, byteCount: SecretKey.byteCount)
            } catch {
                throw .binaryDecodingError
            }
            guard let parsedSecretKey = SecretKey(secretKeyData) else {
                throw .invalidSecretKey
            }
            secretKey = parsedSecretKey
            publicKey = parsedSecretKey.publicKey
        } else {
            let pubkeyData: [UInt8]
            do {
                pubkeyData = try [UInt8](parsing: &input, byteCount: PublicKey.compressedLength)
            } catch {
                throw .binaryDecodingError
            }
            guard let parsedPubkey = PublicKey(pubkeyData, skipCheck: true) else {
                throw .invalidPublicKeyEncoding
            }
            guard parsedPubkey.check() else {
                throw .invalidPublicKey
            }
            secretKey = nil
            publicKey = parsedPubkey
        }
        guard depth != 0 || parentFingerprint == .zero else {
            throw .zeroDepthNonZeroFingerprint
        }
        guard depth != 0 || index == 0 else {
            throw .zeroDepthNonZeroIndex
        }
        self.init(
            secretKey: secretKey, publicKey: publicKey, chainCode: chainCode, parentFingerprint: parentFingerprint,
            depth: depth, index: index, mainnet: isMainnet)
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
            if secretKey != nil {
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
        out.append(index, as: UInt32.self, .bigEndian)
        out.append(contentsOf: chainCode)
        if let secretKey {
            out.append(0)
            out.append(contentsOf: secretKey.data)
        } else {
            out.append(contentsOf: publicKey.data)
        }
    }
}

private let mainHDKeyVersionPrivate = UInt32(0xe4ad_8804) // LE: 0x0488ade4
private let mainHDKeyVersionPublic = UInt32(0x1eb2_8804) // LE: 0x0488b21e
private let testHDKeyVersionPrivate = UInt32(0x9483_3504) // LE: 0x04358394
private let testHDKeyVersionPublic = UInt32(0xcf87_3504) // LE: 0x043587cf
