import Crypto

public import struct BitcoinCrypto.ECDSASignature
public import struct BitcoinCrypto.PublicKey
public import typealias BitcoinCrypto.SHA256 // Internal
public import struct BitcoinCrypto.SecretKey

/// Extensions for BIP341 taproot.
extension SecretKey {
    public var taprootInternalKey: PublicKey {
        PublicKey(self, requireEvenY: true)
    }

    public func taprootSecretKey(_ scriptTree: TapscriptTree? = nil) -> Self {
        let merkleRoot: [UInt8] = if let scriptTree { scriptTree.calcMerkleRoot().1 } else { [] }
        let tweak = taprootInternalKey.tapTweak(merkleRoot: merkleRoot)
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
        let merkleRoot: [UInt8] = if let scriptTree { scriptTree.calcMerkleRoot().1 } else { [] }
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
    public func computeControlBlocks(_ givenScriptTree: TapscriptTree?) -> (
        merkleRoot: [UInt8], leafHashes: [[UInt8]], controlBlocks: [[UInt8]]
    ) {
        guard let givenScriptTree else {
            return ([], [], [])
        }
        let (treeInfo, merkleRoot) = givenScriptTree.calcMerkleRoot()
        let leafHashes = treeInfo.map {
            let (leaf, _) = $0
            return leaf.leafHash
        }
        let controlBlocks = treeInfo.map { leafInfo in
            let (scriptLeaf, path) = leafInfo
            guard case .leaf(let leafVersion, _) = scriptLeaf else { fatalError() }
            return computeControlBlock(merkleRoot: merkleRoot, leafVersion: leafVersion, path: path)
        }
        return (merkleRoot, leafHashes, controlBlocks)
    }

    /// Self is an x-only public key.
    private func computeControlBlock(merkleRoot: [UInt8], leafVersion: Int, path: [UInt8]) -> [UInt8] {
        let outputKey = taprootOutputKey(merkleRoot: merkleRoot)
        let outputKeyYParityBit = UInt8(outputKey.hasEvenY ? 0 : 1)
        let controlByte = [UInt8(leafVersion) + outputKeyYParityBit]

        var controlBlock = [UInt8]()
        controlBlock.reserveCapacity(controlByte.count + xOnlyData.count + path.count)
        controlBlock.append(contentsOf: controlByte)
        controlBlock.append(contentsOf: xOnlyData)
        controlBlock.append(contentsOf: path)
        return controlBlock
    }
}

extension ECDSASignature {
    /// Standard Schnorr signature extended with the sighash type byte.
    public static let schnorrSignatureExtendedLength = 65
}
