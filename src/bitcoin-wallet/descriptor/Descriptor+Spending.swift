public import BitcoinBase
public import BitcoinCrypto
public import BitcoinMiniscript
import Crypto

extension Descriptor {
    /// A leaf of a `tr()` descriptor's script tree, with what spending through it needs.
    public struct TapLeaf: Sendable {
        /// The leaf's Miniscript expression, with its keys in hex.
        public let miniscript: Miniscript
        /// The leaf's script.
        public let script: Script
        /// The BIP341 leaf hash, which tapscript signatures commit to.
        public let leafHash: TapLeafHash
        /// The control block proving the leaf is part of the output key.
        public let controlBlock: ControlBlock
        /// The leaf's depth in the tree: 0 for a tree that is a single leaf.
        public let depth: Int
    }

    /// The leaves of a `tr()` descriptor's script tree, from left to right; empty for other descriptors, and while
    /// some key doesn't stand for a single public key.
    public var tapLeaves: [TapLeaf] {
        guard case .tr(let internalKey, let tree?) = self, let internalKey = Self.xOnly(internalKey) else { return [] }
        let leaves = tree.leaves.compactMap(\.miniscript)
        guard leaves.count == tree.leaves.count, let scriptTree = Self.scriptTree(tree) else { return [] }
        let (_, leafHashes, controlBlocks) = internalKey.computeControlBlocks(scriptTree)
        var depths = [Int]()
        var pending = [(tree, 0)]
        while let (node, depth) = pending.popLast() {
            switch node {
            case .leaf: depths.append(depth)
            case .branch(let left, let right): pending += [(right, depth + 1), (left, depth + 1)]
            }
        }
        return leaves.enumerated().map { i, miniscript in
            TapLeaf(
                miniscript: miniscript, script: Script(miniscript.compiled),
                leafHash: TapLeafHash(unchecked: leafHashes[i]),
                controlBlock: ControlBlock(unchecked: controlBlocks[i]), depth: depths[i])
        }
    }

    /// The x-only internal key of a `tr()` descriptor, with an even Y coordinate.
    public var tapInternalKey: PublicKey? {
        guard case .tr(let internalKey, _) = self else { return nil }
        return Self.xOnly(internalKey)
    }

    /// The merkle root of a `tr()` descriptor's script tree; `nil` without a tree.
    public var tapMerkleRoot: TapNodeHash? {
        guard case .tr(_, let tree?) = self, tapInternalKey != nil, let scriptTree = Self.scriptTree(tree)
        else { return nil }
        return scriptTree.merkleRoot
    }

    private static func scriptTree(_ tree: TapTree) -> TapscriptTree? {
        switch tree {
        case .leaf(let leaf):
            leaf.miniscript.map { .leaf(.init(Script($0.compiled))) }
        case .branch(let left, let right):
            scriptTree(left).flatMap { left in scriptTree(right).map { .branch(left, $0) } }
        }
    }

    /// The key a key expression stands for.
    private static func resolved(_ key: DescriptorKey) -> PublicKey? { (try? key.resolved()) ?? nil }

    /// The x-only key, with an even Y coordinate, a taproot key expression stands for.
    static func xOnly(_ key: DescriptorKey) -> PublicKey? {
        resolved(key).flatMap { PublicKey(xOnly: [UInt8]($0.xOnlyData)) }
    }

    /// The output script; `nil` while some key doesn't stand for a single public key, and for a malformed script.
    public var outputScript: Script? {
        switch self {
        case .pk(let key):
            return Self.resolved(key).map { .payToPubkey($0) }
        case .pkh(let key):
            return Self.resolved(key).map { .payToPubkeyHash($0) }
        case .wpkh(let key):
            return Self.resolved(key).map { .payToWitnessPubkeyHash($0) }
        case .addr(let address):
            return Address(address)?.script
        case .multisig(let required, let keys):
            let keys = keys.compactMap(Self.resolved)
            guard keys.count == self.keys.count, (1...16).contains(keys.count), (1...keys.count).contains(required)
            else { return nil }
            return Script(
                [.constant(UInt8(required))] + keys.map { .pushBytes($0.data) }
                    + [.constant(UInt8(keys.count)), .checkMultisig])
        case .rawtr(let outputKey):
            return Self.xOnly(outputKey).map { [.constant(1), .pushBytes([UInt8]($0.xOnlyData))] }
        case .raw(let script):
            return try? Script(script)
        case .wsh(let miniscript):
            return miniscript.miniscript.map { .payToWitnessScriptHash(Script($0.compiled)) }
        case .tr(let internalKey, let tree):
            guard let internalKey = Self.xOnly(internalKey) else { return nil }
            guard let tree else { return .payToTaproot(internalKey: internalKey) }
            return Self.scriptTree(tree).map { .payToTaproot(internalKey: internalKey, script: $0) }
        }
    }

    /// The address of a `pkh()`, `wpkh()`, `wsh()`, `tr()`, `rawtr()` or `addr()` descriptor; `nil` for other
    /// descriptors, and while some key doesn't stand for a single public key.
    ///
    /// An `addr()` descriptor gives its own address, whatever `network` is.
    public func address(network: WalletNetwork = .mainnet) -> Address? {
        switch self {
        case .addr(let address): return Address(address)
        case .pkh(let key): return Self.resolved(key).map { .legacy(LegacyAddress($0, network: network)) }
        case .wpkh(let key): return Self.resolved(key).map { .segwit(SegwitAddress($0, network: network)) }
        case .wsh(let miniscript):
            return miniscript.miniscript.map { .segwit(SegwitAddress(Script($0.compiled), network: network)) }
        case .rawtr, .tr:
            guard let script = outputScript, case .pushBytes(let program) = script.ops.last,
                let outputKey = PublicKey(xOnly: program)
            else { return nil }
            return .taproot(TaprootAddress(outputKey: outputKey, network: network))
        default: return nil
        }
    }

    /// The largest witness spending a `wpkh()`, `wsh()` or `tr()` output can need, in bytes (which are also its
    /// weight units), with signatures at their largest; `nil` for other descriptors, a `wsh()` that can't be
    /// satisfied, and while some key doesn't stand for a single public key.
    ///
    /// For `tr()` it is the largest of the key path and every leaf's script path. Unlike Bitcoin Core, which
    /// assumes the key path, it is an upper bound for every way of spending.
    public var maxWitnessSize: Int? {
        func compactSize(_ n: Int) -> Int { n < 0xfd ? 1 : n <= 0xffff ? 3 : 5 }
        func element(_ size: Int) -> Int { compactSize(size) + size }
        guard outputScript != nil else { return nil }
        switch self {
        case .wpkh:
            // A signature of up to 72 bytes with its sighash byte, and the compressed key.
            return compactSize(2) + element(73) + element(PublicKey.compressedLength)
        case .wsh(let miniscript):
            guard let miniscript = miniscript.miniscript, let satisfaction = miniscript.resources.satisfaction else {
                return nil
            }
            let script = miniscript.resources.scriptSize
            return compactSize(satisfaction.elements + 1) + satisfaction.size + element(script)
        case .tr:
            // A 64-byte Schnorr signature, with a sighash byte.
            var largest = compactSize(1) + element(65)
            for leaf in tapLeaves {
                guard let satisfaction = leaf.miniscript.resources.satisfaction else { continue }
                let size =
                    compactSize(satisfaction.elements + 2) + satisfaction.size + element(leaf.script.binarySize)
                    + element(leaf.controlBlock.serialized.count)
                largest = max(largest, size)
            }
            return largest
        default:
            return nil
        }
    }

    /// The witness that spends a `wpkh()` or `wsh()` output, or the smallest script-path witness of a `tr()` output,
    /// with what `satisfier` provides: for `wpkh()` the signature and the key, otherwise the satisfaction followed by
    /// the script (and, for `tr()`, the control block).
    ///
    /// Tapscript signatures commit to the leaf; when they come from a satisfier, use
    /// ``witness(allowMalleable:using:)`` to give each leaf its own. The key path isn't tried: its witness is the
    /// signature alone.
    ///
    /// - Throws: `SatisfactionError`; `unavailable` for other descriptors, and while some key doesn't stand for a
    ///   single public key.
    public func witness(
        using satisfier: some MiniscriptSatisfier, allowMalleable: Bool = false
    ) throws(SatisfactionError) -> [[UInt8]] {
        if case .wpkh(let key) = self {
            guard let key = Self.resolved(key), let compressed = key.compressedData,
                case .available(let signature) = satisfier.signature(for: key, in: .p2wsh)
            else { throw .unavailable }
            return [signature, compressed]
        }
        if case .wsh(let descriptorMiniscript) = self {
            guard let miniscript = descriptorMiniscript.miniscript else { throw .unavailable }
            let satisfaction = try miniscript.satisfaction(using: satisfier, allowMalleable: allowMalleable)
            return satisfaction.witness + [Script(miniscript.compiled).data]
        }
        return try witness(allowMalleable: allowMalleable) { _ in satisfier }
    }

    /// The smallest script-path witness of a `tr()` output, satisfying each leaf with the satisfier `satisfier`
    /// gives for it.
    ///
    /// - Throws: `SatisfactionError`: `unavailable` when no leaf can be satisfied, `malleable` when only
    ///   malleable satisfactions were found.
    public func witness(
        allowMalleable: Bool = false, using satisfier: (TapLeaf) -> any MiniscriptSatisfier
    ) throws(SatisfactionError) -> [[UInt8]] {
        var best: [[UInt8]]?
        var error = SatisfactionError.unavailable
        for leaf in tapLeaves {
            let satisfaction: Satisfaction
            do throws(SatisfactionError) {
                satisfaction = try leaf.miniscript.satisfaction(using: satisfier(leaf), allowMalleable: allowMalleable)
            } catch let failure {
                if failure == .malleable { error = .malleable }
                continue
            }
            let witness = satisfaction.witness + [leaf.script.data, leaf.controlBlock.serialized]
            if best.map({ Self.size($0) > Self.size(witness) }) ?? true { best = witness }
        }
        guard let best else { throw error }
        return best
    }

    private static func size(_ witness: [[UInt8]]) -> Int { witness.reduce(0) { $0 + $1.count } }
}
