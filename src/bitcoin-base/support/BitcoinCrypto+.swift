import Crypto

public import struct BitcoinCrypto.ECDSASignature
public import struct BitcoinCrypto.PublicKey
public import typealias BitcoinCrypto.SHA256 // Internal
public import struct BitcoinCrypto.SecretKey

/// Extensions for BIP341 taproot.
extension SecretKey {
    /// The key that signs for a taproot output with this internal key and script tree, for a key path spend (BIP341).
    ///
    /// - Parameter scriptTree: The output's script tree, or `nil` for an output with none.
    public func taprootSecretKey(_ scriptTree: TapscriptTree? = nil) -> Self {
        let merkleRoot = scriptTree?.merkleRoot.bytes ?? []
        let tweak = xOnlyPublicKey.tapTweak(merkleRoot: merkleRoot)
        guard let tweaked = xOnlyTweaked(by: tweak) else {
            preconditionFailure("A BIP341 tweak, a tagged hash, is invalid with negligible probability")
        }
        return tweaked
    }
}

/// Extensions for BIP341 taproot.
extension PublicKey {
    /// The key with this X coordinate and an even Y: the point a BIP340 x-only key stands for.
    package var evenY: PublicKey {
        if hasEvenY && isCompressed { return self }
        guard let key = PublicKey(xOnly: Array(xOnlyData), hasEvenY: true) else {
            preconditionFailure("A public key's X coordinate is on the curve")
        }
        return key
    }

    /// The BIP341 tweak of this key's x-only key; only the X coordinate counts.
    package func tapTweak(merkleRoot: [UInt8]) -> [UInt8] {
        var hasher = SHA256.Tag.tapTweak.makeHasher()
        withXOnlySpan { hasher.update(bytes: $0.bytes) }
        hasher.update(bytes: merkleRoot.span.bytes)
        return [UInt8](hasher.finalize())
    }

    /// Used in BitcoinWallet/TaprootAddress.
    package func taprootOutputKey(_ scriptTree: TapscriptTree? = nil) -> PublicKey {
        let merkleRoot = scriptTree?.merkleRoot.bytes ?? []
        return taprootOutputKey(merkleRoot: merkleRoot)
    }

    /// Used in BIP341 tests as well as internally.
    package func taprootOutputKey(merkleRoot: [UInt8]) -> PublicKey {
        guard let outputKey = evenY.xOnlyTweaked(by: tapTweak(merkleRoot: merkleRoot)) else {
            preconditionFailure("A BIP341 tweak, a tagged hash, is invalid with negligible probability")
        }
        return outputKey
    }

    /// The merkle root, leaf hashes and control blocks of a script tree for this internal key; only the key's X
    /// coordinate counts.
    package func computeControlBlocks(_ givenScriptTree: TapscriptTree?) -> (
        merkleRoot: [UInt8], leafHashes: [[UInt8]], controlBlocks: [[UInt8]]
    ) {
        guard let givenScriptTree else { return ([], [], []) }
        let (leaves, merkleRoot) = givenScriptTree.leavesWithPaths()
        return (
            merkleRoot, leaves.map(\.leaf.hash.bytes),
            leaves.map { controlBlock(merkleRoot: merkleRoot, leaf: $0.leaf, path: $0.path) }
        )
    }

    /// The control block for a leaf with merkle path `path` in the tree with `merkleRoot`, with this as the
    /// internal key; only its X coordinate counts.
    package func controlBlock(merkleRoot: [UInt8], leaf: TapscriptTree.Leaf, path: [UInt8]) -> [UInt8] {
        let outputKey = taprootOutputKey(merkleRoot: merkleRoot)
        let controlByte = UInt8(leaf.version) | (outputKey.hasEvenY ? 0 : 1)
        return [controlByte] + Array(xOnlyData) + path
    }
}

extension ECDSASignature {
    /// Standard Schnorr signature extended with the sighash type byte.
    package static let schnorrSignatureExtendedLength = 65
}
