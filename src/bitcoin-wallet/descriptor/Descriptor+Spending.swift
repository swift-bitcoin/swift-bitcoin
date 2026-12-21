public import BitcoinBase
import BitcoinCrypto
public import BitcoinMiniscript
import Crypto

extension Descriptor {
    /// A leaf of a `tr()` descriptor's script tree, with what spending through it needs.
    public struct TapLeaf: Sendable {
        public let miniscript: Miniscript
        /// The leaf's script.
        public let script: Script
        /// The BIP341 leaf hash, which Tapscript signatures commit to.
        public let leafHash: [UInt8]
        /// The control block proving the leaf is part of the output key.
        public let controlBlock: [UInt8]
    }

    /// The leaves of a `tr()` descriptor's script tree, from left to right; empty for other descriptors.
    public var tapLeaves: [TapLeaf] {
        guard case .tr(let internalKey, let tree?) = self else { return [] }
        let (_, leafHashes, controlBlocks) = internalKey.computeControlBlocks(Self.scriptTree(tree))
        return tree.leaves.enumerated().map { i, miniscript in
            TapLeaf(
                miniscript: miniscript, script: Script(miniscript.evaluated), leafHash: leafHashes[i],
                controlBlock: controlBlocks[i])
        }
    }

    private static func scriptTree(_ tree: TapTree) -> TapscriptTree {
        switch tree {
        case .leaf(let miniscript): .leaf(Int(tapscriptLeafVersion), Script(miniscript.evaluated).data)
        case .branch(let left, let right): .branch(scriptTree(left), scriptTree(right))
        }
    }

    /// BIP342's leaf version.
    private static let tapscriptLeafVersion: UInt8 = 0xc0

    /// The output script; `nil` for a malformed key or script.
    public var outputScript: Script? {
        switch self {
        case .pk(let key):
            return PublicKey(key).map { .payToPubkey($0) }
        case .addr(let address):
            return Address(address)?.script
        case .multisig(let required, let keys):
            guard keys.allSatisfy({ PublicKey($0) != nil }) else { return nil }
            return Script([.constant(UInt8(required))] + keys.map { .pushBytes($0) } + [.constant(UInt8(keys.count)), .checkMultisig])
        case .rawtr(let outputKey):
            return [.constant(1), .pushBytes(outputKey)]
        case .raw(let script):
            return try? Script(script)
        case .wsh(let miniscript):
            return .payToWitnessScriptHash(Script(miniscript.evaluated))
        case .tr(let internalKey, let tree):
            return .payToTaproot(internalKey: internalKey, script: tree.map(Self.scriptTree))
        }
    }

    /// The address of a `wsh()`, `tr()`, `rawtr()` or `addr()` descriptor.
    public func address(network: WalletNetwork = .mainnet) -> String? {
        switch self {
        case .addr(let address): return address
        case .wsh(let miniscript): return SegwitAddress(Script(miniscript.evaluated), network: network).description
        case .rawtr, .tr:
            guard let script = outputScript, case .pushBytes(let program) = script.ops.last else { return nil }
            return try? SegwitAddressEncoder(hrp: network.bech32HRP, version: 1).encode(program)
        default: return nil
        }
    }

    /// The largest witness spending a `wsh()` or `tr()` output can need, in bytes (which are also its weight units),
    /// with signatures at their largest; `nil` for other descriptors or a `wsh()` that can't be satisfied.
    ///
    /// For `tr()` it is the largest of the key path and every leaf's script path. Unlike Bitcoin Core, which
    /// assumes the key path, it is an upper bound for every way of spending.
    public var maxWitnessSize: Int? {
        func compactSize(_ n: Int) -> Int { n < 0xfd ? 1 : n <= 0xffff ? 3 : 5 }
        func element(_ size: Int) -> Int { compactSize(size) + size }
        switch self {
        case .wsh(let miniscript):
            guard let satisfaction = miniscript.resources.satisfaction else { return nil }
            let script = miniscript.resources.scriptSize
            return compactSize(satisfaction.elements + 1) + satisfaction.size + element(script)
        case .tr:
            // A 64-byte Schnorr signature, with a sighash byte.
            var largest = compactSize(1) + element(65)
            for leaf in tapLeaves {
                guard let satisfaction = leaf.miniscript.resources.satisfaction else { continue }
                let size =
                    compactSize(satisfaction.elements + 2) + satisfaction.size + element(leaf.script.binarySize)
                    + element(leaf.controlBlock.count)
                largest = max(largest, size)
            }
            return largest
        default:
            return nil
        }
    }

    /// The witness that spends a `wsh()` output, or the smallest script-path witness of a `tr()` output, with what
    /// `satisfier` provides: the satisfaction followed by the script (and, for `tr()`, the control block).
    ///
    /// Tapscript signatures commit to the leaf; when they come from a satisfier, use
    /// ``witness(allowMalleable:using:)`` to give each leaf its own. The key path isn't tried: its witness is the
    /// signature alone.
    ///
    /// - Throws: ``SatisfactionError``; `unavailable` for descriptors other than `wsh()` and `tr()`.
    public func witness(
        using satisfier: some MiniscriptSatisfier, allowMalleable: Bool = false
    ) throws(SatisfactionError) -> [[UInt8]] {
        if case .wsh(let miniscript) = self {
            let satisfaction = try miniscript.satisfaction(using: satisfier, allowMalleable: allowMalleable)
            return satisfaction.witness + [Script(miniscript.evaluated).data]
        }
        return try witness(allowMalleable: allowMalleable) { _ in satisfier }
    }

    /// The smallest script-path witness of a `tr()` output, satisfying each leaf with the satisfier `satisfier`
    /// gives for it.
    ///
    /// - Throws: ``SatisfactionError``: `unavailable` when no leaf can be satisfied, `malleable` when only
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
            let witness = satisfaction.witness + [leaf.script.data, leaf.controlBlock]
            if best.map({ Self.size($0) > Self.size(witness) }) ?? true { best = witness }
        }
        guard let best else { throw error }
        return best
    }

    private static func size(_ witness: [[UInt8]]) -> Int { witness.reduce(0) { $0 + $1.count } }
}
