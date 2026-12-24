import Crypto

public import struct BitcoinCrypto.PublicKey // Internal
public import struct BitcoinCrypto.VarInt // Internal

/// A taproot script tree: a binary tree of scripts, any of which can spend a taproot output by its script path
/// (BIP341).
///
/// Build a tree with ``init(_:)-([Script])`` for tapscript leaves, or from ``Leaf`` values, or by nesting
/// ``leaf(_:)`` and ``branch(_:_:)`` for a shape of your own. Commit to it in an output with
/// ``Script/payToTaproot(internalKey:script:)``, and spend a leaf with its script and the
/// ``controlBlock(forLeafAt:internalKey:)`` in the witness.
public indirect enum TapscriptTree: Hashable, Sendable {
    /// A script.
    case leaf(Leaf)

    /// Two subtrees.
    case branch(TapscriptTree, TapscriptTree)

    /// A script in a tree, with the version of the rules it runs under.
    public struct Leaf: Hashable, Sendable {
        /// The leaf version of tapscript, the script rules of BIP342.
        public static let tapscriptVersion = 0xc0

        /// Creates a tapscript leaf.
        public init(_ script: Script) {
            self.script = script
            self.version = Self.tapscriptVersion
        }

        /// Creates a leaf with a leaf version.
        ///
        /// - Returns: `nil` unless `version` is a valid leaf version: even, at most `0xfe` and not `0x50`, which
        ///   would make the leaf look like an annex.
        public init?(_ script: Script, version: Int) {
            guard (0...0xfe).contains(version), version % 2 == 0, version != 0x50 else { return nil }
            self.script = script
            self.version = version
        }

        /// The leaf's script.
        public let script: Script

        /// The leaf's version, ``tapscriptVersion`` for tapscript.
        public let version: Int

        /// The leaf's hash, the BIP341 `TapLeaf` tagged hash of its version and script.
        public var hash: TapLeafHash {
            TapLeafHash(unchecked: tapLeafHash(version: UInt8(version), script: script.data.span))
        }
    }

    /// Creates a tree with `scripts` as tapscript leaves, in order.
    ///
    /// The tree is as balanced as it can be with the first leaves deepest: its left branch holds the largest power of
    /// two of the leaves that is less than their number, and each branch is built the same way.
    ///
    /// - Returns: `nil` for no scripts.
    public init?(_ scripts: [Script]) {
        self.init(scripts.map(Leaf.init))
    }

    /// Creates a tree with `leaves`, in order, as balanced as ``init(_:)-([Script])`` makes it.
    ///
    /// - Returns: `nil` for no leaves.
    public init?(_ leaves: [Leaf]) {
        guard !leaves.isEmpty else { return nil }
        self = Self.balanced(leaves[...])
    }

    private static func balanced(_ leaves: ArraySlice<Leaf>) -> Self {
        guard leaves.count > 1 else { return .leaf(leaves[leaves.startIndex]) }
        var leftCount = 1
        while leftCount * 2 < leaves.count { leftCount *= 2 }
        let split = leaves.startIndex + leftCount
        return .branch(balanced(leaves[..<split]), balanced(leaves[split...]))
    }

    /// The tree's leaves, from left to right.
    public var leaves: [Leaf] {
        switch self {
        case .leaf(let leaf): [leaf]
        case .branch(let left, let right): left.leaves + right.leaves
        }
    }

    /// The tree's merkle root, which the taproot output key commits to.
    public var merkleRoot: TapNodeHash { TapNodeHash(unchecked: leavesWithPaths().merkleRoot) }

    /// The control block that proves the leaf at `index`, among ``leaves``, is in the tree that `internalKey`
    /// commits to: the witness element after the leaf's script when it spends.
    ///
    /// Only the internal key's X coordinate counts.
    ///
    /// - Returns: `nil` unless there's a leaf at `index`.
    public func controlBlock(forLeafAt index: Int, internalKey: PublicKey) -> ControlBlock? {
        let (leaves, merkleRoot) = leavesWithPaths()
        guard leaves.indices.contains(index) else { return nil }
        return ControlBlock(
            unchecked: internalKey.controlBlock(
                merkleRoot: merkleRoot, leaf: leaves[index].leaf, path: leaves[index].path))
    }

    /// Every leaf, from left to right, with its merkle path: the hashes of its siblings, from the leaf up.
    package func leavesWithPaths() -> (leaves: [(leaf: Leaf, path: [UInt8])], merkleRoot: [UInt8]) {
        switch self {
        case .leaf(let leaf):
            return ([(leaf, [])], leaf.hash.bytes)
        case .branch(let left, let right):
            let (leftLeaves, leftHash) = left.leavesWithPaths()
            let (rightLeaves, rightHash) = right.leavesWithPaths()
            let leaves =
                leftLeaves.map { ($0.leaf, $0.path + rightHash) } + rightLeaves.map { ($0.leaf, $0.path + leftHash) }
            // A branch hashes its children's hashes in byte order.
            let (first, second) =
                leftHash.lexicographicallyPrecedes(rightHash) ? (leftHash, rightHash) : (rightHash, leftHash)
            return (leaves, tapBranchHash(first.span, second.span))
        }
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
