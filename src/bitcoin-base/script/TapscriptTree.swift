import Crypto

public import struct BitcoinCrypto.PublicKey // Internal
public import struct BitcoinCrypto.SecretKey
public import struct BitcoinCrypto.VarInt // Internal

public indirect enum TapscriptTree: Equatable, Sendable {
    // Int is the leaf_version. Its value should be 0xc0 (or 0xc1) for BIP342.
    // Data is the script data.
    case leaf(Int, [UInt8])
    case branch(Self, Self)

    public init(_ scripts: [[UInt8]], leafVersion v: Int) {
        // TODO: Implement tapscript for any number of script leafs
        precondition(!scripts.isEmpty && scripts.count <= 8)
        self =
            switch scripts.count {
            case 1:
                TapscriptTree.leaf(v, scripts[0])
            case 2:
                TapscriptTree.branch(
                    .leaf(v, scripts[0]),
                    .leaf(v, scripts[1]))
            case 3:
                TapscriptTree.branch(
                    .branch(
                        .leaf(v, scripts[0]),
                        .leaf(v, scripts[1])),
                    .leaf(v, scripts[2]))
            case 4:
                TapscriptTree.branch(
                    .branch(
                        .leaf(v, scripts[0]),
                        .leaf(v, scripts[1])),
                    .branch(
                        .leaf(v, scripts[2]),
                        .leaf(v, scripts[3])))
            case 5:
                TapscriptTree.branch(
                    .branch(
                        .branch(
                            .leaf(v, scripts[0]),
                            .leaf(v, scripts[1])),
                        .branch(
                            .leaf(v, scripts[2]),
                            .leaf(v, scripts[3]))),
                    .leaf(v, scripts[4]))
            case 6:
                TapscriptTree.branch(
                    .branch(
                        .branch(
                            .leaf(v, scripts[0]),
                            .leaf(v, scripts[1])),
                        .branch(
                            .leaf(v, scripts[2]),
                            .leaf(v, scripts[3]))),
                    .branch(
                        .leaf(v, scripts[4]),
                        .leaf(v, scripts[5])))
            case 7:
                TapscriptTree.branch(
                    .branch(
                        .branch(
                            .leaf(v, scripts[0]),
                            .leaf(v, scripts[1])),
                        .branch(
                            .leaf(v, scripts[2]),
                            .leaf(v, scripts[3]))),
                    .branch(
                        .branch(
                            .leaf(v, scripts[4]),
                            .leaf(v, scripts[5])),
                        .leaf(v, scripts[6])))
            case 8:
                TapscriptTree.branch(
                    .branch(
                        .branch(
                            .leaf(v, scripts[0]),
                            .leaf(v, scripts[1])),
                        .branch(
                            .leaf(v, scripts[2]),
                            .leaf(v, scripts[3]))),
                    .branch(
                        .branch(
                            .leaf(v, scripts[4]),
                            .leaf(v, scripts[5])),
                        .branch(
                            .leaf(v, scripts[6]),
                            .leaf(v, scripts[7]))))
            default:
                preconditionFailure()
            }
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
