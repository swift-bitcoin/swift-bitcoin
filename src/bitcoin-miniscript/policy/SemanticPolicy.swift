import BitcoinCrypto
import BitcoinMiniscriptCore

public import struct BitcoinBase.Transaction

/// What a policy or Miniscript expression allows, without weights or encoding: keys, timelocks and hashes combined by
/// thresholds. Lifting an expression (``Miniscript/lifted()``) gives its semantic policy, for analysis.
///
/// `and` and `or` are thresholds: `thresh(n,…)` of `n` subpolicies and `thresh(1,…)`. As in rust-miniscript, lifting
/// gives the ``normalized`` form.
public indirect enum SemanticPolicy: Hashable, Sendable, CustomStringConvertible {
    /// `UNSATISFIABLE`: nothing can spend.
    case unsatisfiable
    /// `TRIVIAL`: anyone can spend.
    case trivial
    /// `pk(K)`: a signature by the key, in hex.
    case key(String)
    /// `after(n)`: the transaction's lock time is at least `n`, a block height or a time.
    case after(Int)
    /// `older(n)`: the spending input's relative lock time is at least `n`, in blocks or time, encoded as in a
    /// sequence.
    case older(Int)
    /// `sha256(H)`: the preimage of a SHA-256 hash.
    case sha256([UInt8])
    /// `hash256(H)`: the preimage of a double SHA-256 hash.
    case hash256([UInt8])
    /// `ripemd160(H)`: the preimage of a RIPEMD-160 hash.
    case ripemd160([UInt8])
    /// `hash160(H)`: the preimage of a HASH160 hash.
    case hash160([UInt8])
    /// `thresh(k,X1,…,Xn)`: at least `k` of the subpolicies. `and` and `or` are thresholds of all and of one.
    case thresh(Int, [SemanticPolicy])

    /// Flattens nested `and`s and `or`s, and removes `TRIVIAL` and `UNSATISFIABLE` subpolicies, as rust-miniscript's
    /// `normalized()`. Doesn't reorder subpolicies; see ``sorted``.
    public var normalized: Self {
        guard case .thresh(let k, let subs) = self else { return self }
        let normalized = subs.map(\.normalized)
        let trivial = normalized.count { $0 == .trivial }
        let unsatisfiable = normalized.count { $0 == .unsatisfiable }
        let n = normalized.count - trivial - unsatisfiable
        let m = max(0, k - trivial)
        let isAnd = m == n
        let isOr = m == 1
        var result = [Self]()
        for sub in normalized {
            switch sub {
            case .trivial, .unsatisfiable: continue
            case .thresh(let subK, let subSubs):
                if isAnd && !isOr && subK == subSubs.count || isOr && !isAnd && subK == 1 {
                    result += subSubs
                } else {
                    result.append(sub)
                }
            default: result.append(sub)
            }
        }
        if m == 0 { return .trivial }
        if m > result.count { return .unsatisfiable }
        if result.count == 1 { return result[0] }
        return .thresh(isAnd ? result.count : isOr ? 1 : m, result)
    }

    /// The same policy with every threshold's subpolicies in a fixed order, so equivalent policies compare equal.
    public var sorted: Self {
        guard case .thresh(let k, let subs) = self else { return self }
        return .thresh(k, subs.map(\.sorted).sorted { $0.description < $1.description })
    }

    /// `and(…)` for a threshold of all its subpolicies, `or(…)` for a threshold of 1, `thresh(k,…)` otherwise.
    public var description: String {
        switch self {
        case .unsatisfiable: "UNSATISFIABLE"
        case .trivial: "TRIVIAL"
        case .key(let key): "pk(\(key))"
        case .after(let n): "after(\(n))"
        case .older(let n): "older(\(n))"
        case .sha256(let h): "sha256(\(h.hex))"
        case .hash256(let h): "hash256(\(h.hex))"
        case .ripemd160(let h): "ripemd160(\(h.hex))"
        case .hash160(let h): "hash160(\(h.hex))"
        case .thresh(let k, let subs):
            k == subs.count && k > 1
                ? "and(\(subs.map(\.description).joined(separator: ",")))"
                : k == 1 && subs.count > 1
                    ? "or(\(subs.map(\.description).joined(separator: ",")))"
                    : "thresh(\(k),\(subs.map(\.description).joined(separator: ",")))"
        }
    }

    // MARK: Analysis

    /// Every key, duplicates included.
    public var keys: [String] {
        switch self {
        case .key(let key): [key]
        case .thresh(_, let subs): subs.flatMap(\.keys)
        default: []
        }
    }

    /// The fewest signatures that satisfy the policy, given everything else it needs; `nil` if it can't be satisfied.
    public var minimumKeys: Int? {
        switch self {
        case .unsatisfiable: return nil
        case .key: return 1
        case .thresh(let k, let subs):
            let counts = subs.compactMap(\.minimumKeys).sorted()
            return counts.count < k ? nil : counts.prefix(k).reduce(0, +)
        default: return 0
        }
    }

    /// The `older` values, sorted, without duplicates.
    public var relativeTimelocks: [Int] { Array(Set(timelocks(older: true))).sorted() }

    /// The `after` values, sorted, without duplicates.
    public var absoluteTimelocks: [Int] { Array(Set(timelocks(older: false))).sorted() }

    private func timelocks(older: Bool) -> [Int] {
        switch self {
        case .older(let n) where older: [n]
        case .after(let n) where !older: [n]
        case .thresh(_, let subs): subs.flatMap { $0.timelocks(older: older) }
        default: []
        }
    }

    /// What is left of the policy for an input with sequence `sequence`: `older` constraints it doesn't satisfy
    /// become `UNSATISFIABLE`, normalized.
    public func at(sequence: Transaction.Input.Sequence) -> Self {
        let satisfier = Satisfier(sequence: sequence)
        return replacing { if case .older(let n) = $0, !satisfier.checkOlder(n) { .unsatisfiable } else { nil } }
    }

    /// What is left of the policy for a transaction with lock time `locktime`: `after` constraints it doesn't
    /// satisfy become `UNSATISFIABLE`, normalized.
    public func at(locktime: Transaction.Locktime) -> Self {
        let satisfier = Satisfier(locktime: locktime)
        return replacing { if case .after(let n) = $0, !satisfier.checkAfter(n) { .unsatisfiable } else { nil } }
    }

    private func replacing(_ replacement: (Self) -> Self?) -> Self {
        func replace(_ policy: Self) -> Self {
            if let replaced = replacement(policy) { return replaced }
            guard case .thresh(let k, let subs) = policy else { return policy }
            return .thresh(k, subs.map(replace))
        }
        return replace(self).normalized
    }
}

extension Policy {
    /// The policy without weights, normalized.
    public var lifted: SemanticPolicy {
        func lift(_ policy: Policy) -> SemanticPolicy {
            switch policy {
            case .unsatisfiable: .unsatisfiable
            case .trivial: .trivial
            case .key(let key): .key(key)
            case .after(let n): .after(n)
            case .older(let n): .older(n)
            case .sha256(let h): .sha256(h)
            case .hash256(let h): .hash256(h)
            case .ripemd160(let h): .ripemd160(h)
            case .hash160(let h): .hash160(h)
            case .and(let x, let y): .thresh(2, [lift(x), lift(y)])
            case .or(_, let x, _, let y): .thresh(1, [lift(x), lift(y)])
            case .thresh(let k, let subs): .thresh(k, subs.map(lift))
            }
        }
        return lift(self).normalized
    }
}

extension Miniscript {
    /// The semantic policy of the expression, normalized, as rust-miniscript lifts it.
    ///
    /// - Throws: ``PolicyError/timelockMixing`` if some satisfaction would need incompatible timelocks (lifting
    ///   would describe spending paths that don't exist), ``PolicyError/limitsExceeded(_:)`` if the script exceeds a
    ///   resource limit, ``PolicyError/rawKeyHash`` for `expr_raw_pkh`.
    public func lifted() throws(PolicyError) -> SemanticPolicy {
        guard properties.k else { throw .timelockMixing }
        let limits = sanityIssues.filter {
            switch $0 {
            case .scriptTooLarge, .tooManyOperations, .tooManyWitnessElements, .stackTooLarge: true
            default: false
            }
        }
        guard limits.isEmpty else { throw .limitsExceeded(limits) }
        guard !tree.root.containsRawKeyHash else { throw .rawKeyHash }
        // The tree type-checked, so its arguments are well-formed.
        let lifted = try! tree.root.fold { (node, children: [SemanticPolicy]) throws(ParseError) -> SemanticPolicy in
            switch node {
            case .arg("0"): return .unsatisfiable
            case .arg("1"): return .trivial
            case .arg: return .trivial // A key, hash or number, used by its fragment below.
            case .wrapper: return children[0]
            case .fragment(let name, let args):
                func argument(_ i: Int) -> String { if case .arg(let value) = args[i] { value } else { "" } }
                switch name {
                case "pk_k", "pk_h": return .key(argument(0))
                case "older": return .older(Int(argument(0))!)
                case "after": return .after(Int(argument(0))!)
                case "sha256": return .sha256([UInt8](hex: argument(0))!)
                case "hash256": return .hash256([UInt8](hex: argument(0))!)
                case "ripemd160": return .ripemd160([UInt8](hex: argument(0))!)
                case "hash160": return .hash160([UInt8](hex: argument(0))!)
                case "and_v", "and_b": return .thresh(2, children)
                case "andor": return .thresh(1, [.thresh(2, [children[0], children[1]]), children[2]])
                case "or_b", "or_c", "or_d", "or_i": return .thresh(1, children)
                case "thresh": return .thresh(Int(argument(0))!, Array(children.dropFirst()))
                case "multi", "multi_a":
                    return .thresh(Int(argument(0))!, args.indices.dropFirst().map { .key(argument($0)) })
                default: preconditionFailure("Unknown fragment \(name)")
                }
            }
        }
        return lifted.normalized
    }
}
