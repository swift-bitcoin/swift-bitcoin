import Crypto

public import struct BitcoinCrypto.PublicKey // Internal
public import struct BitcoinCrypto.SecretKey
public import struct BitcoinCrypto.VarInt // Internal

public indirect enum TapscriptTree: Equatable, Sendable {
    // Int is the leaf_version. Its value should be 0xc0 (or 0xc1) for BIP342.
    // Data is the script data.
    case leaf(Int, [UInt8])
    case branch(Self, Self)

    /// Creates a tree with `scripts` as its leaves, in order, all with the same leaf version.
    ///
    /// The tree is as balanced as it can be with the first leaves deepest: its left branch holds the largest power of
    /// two of the leaves that is less than their number, and each branch is built the same way.
    ///
    /// - Returns: `nil` for no scripts.
    public init?(_ scripts: [[UInt8]], leafVersion v: Int) {
        guard !scripts.isEmpty else { return nil }
        self = Self.balanced(scripts[...], leafVersion: v)
    }

    private static func balanced(_ scripts: ArraySlice<[UInt8]>, leafVersion: Int) -> Self {
        guard scripts.count > 1 else { return .leaf(leafVersion, scripts[scripts.startIndex]) }
        var leftCount = 1
        while leftCount * 2 < scripts.count { leftCount *= 2 }
        let split = scripts.startIndex + leftCount
        return .branch(
            balanced(scripts[..<split], leafVersion: leafVersion), balanced(scripts[split...], leafVersion: leafVersion))
    }

    /// Calculates the merkle root as well as some additional tree info for generating control blocks.
    public func calcMerkleRoot() -> ([(TapscriptTree, [UInt8])], [UInt8]) {
        switch self {
        case .leaf(_, _):
            return ([(self, [])], leafHash)
        case .branch(let scriptTreeLeft, let scriptTreeRight):
            let (left, leftHash) = scriptTreeLeft.calcMerkleRoot()
            let (right, rightHash) = scriptTreeRight.calcMerkleRoot()
            let ret = left.map { ($0, $1 + rightHash) } + right.map { ($0, $1 + leftHash) }
            let invertHashes = rightHash.hex < leftHash.hex
            let newLeftHash = invertHashes ? rightHash : leftHash
            let newRightHash = invertHashes ? leftHash : rightHash
            let branchHash = tapBranchHash(newLeftHash.span, newRightHash.span)
            return (ret, branchHash)
        }
    }

    public var leafs: [TapscriptTree] { leafs() }

    private func leafs(_ partial: [TapscriptTree] = []) -> [TapscriptTree] {
        switch self {
        case .leaf(_, _):
            return partial + [self]
        case .branch(let left, let right):
            return left.leafs(partial) + right.leafs(partial)
        }
    }

    var leafHash: [UInt8] {
        guard case .leaf(let version, let scriptData) = self else {
            preconditionFailure("Needs to be a leaf.")
        }
        return tapLeafHash(version: UInt8(version), script: scriptData.span)
    }

    public func getOutputKey(secretKey: SecretKey) -> [UInt8] {
        let internalKey = PublicKey(secretKey, requireEvenY: true)
        let outputKey = internalKey.taprootOutputKey(self)
        return Array(outputKey.xOnlyData)
    }
}

/// BIP341: `taggedHash("TapLeaf", leaf_version || compact_size(script_size) || script)`. Pieces are fed to the hasher directly, with no concatenated intermediate.
package func tapLeafHash(version: UInt8, script: Span<UInt8>) -> [UInt8] {
    var hasher = SHA256.Tag.tapLeaf.makeHasher()
    withUnsafeBytes(of: version) { unsafe hasher.update(bufferPointer: $0) }
    hasher.update(bytes: VarInt(script.count).data.span.bytes)
    hasher.update(bytes: script.bytes)
    return [UInt8](hasher.finalize())
}

/// BIP341: `taggedHash("TapBranch", left || right)`. Pieces are fed to the hasher directly, with no concatenated intermediate.
package func tapBranchHash(_ left: Span<UInt8>, _ right: Span<UInt8>) -> [UInt8] {
    var hasher = SHA256.Tag.tapBranch.makeHasher()
    hasher.update(bytes: left.bytes)
    hasher.update(bytes: right.bytes)
    return [UInt8](hasher.finalize())
}
