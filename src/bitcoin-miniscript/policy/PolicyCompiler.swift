import BitcoinCrypto
import BitcoinMiniscriptCore

extension Policy {
    /// The cheapest non-malleable Miniscript expression that implements the policy, as rust-miniscript's compiler
    /// finds it.
    ///
    /// The cost of an expression is its script size plus the expected size of the witness that spends it, with the
    /// probabilities that the weights of `or` give each branch. The compiler tries the fragments and wrappers that
    /// can implement each part of the policy and keeps, for every combination of type properties, the cheapest
    /// candidate. It is exponential in the depth of the policy: compile policies of the size of real spending
    /// conditions.
    ///
    /// - Throws: ``PolicyError``: `duplicateKey`, `timelockMixing`, `noSignatureRequired` if some way of satisfying the
    ///   policy needs no signature, `noNonMalleableCompilation`, `limitsExceeded(_:)`, and `invalidMiniscript(_:)` for
    ///   keys that aren't valid in `context`.
    public func compile(context: Miniscript.Context = .p2wsh) throws(PolicyError) -> Miniscript {
        try validate()
        guard Set(keys).count == keys.count else { throw .duplicateKey }
        guard isSafe else { throw .noSignatureRequired }
        var compiler = PolicyCompiler(context: context)
        guard let best = compiler.best(self, type: .B, satisfaction: 1, dissatisfaction: nil) else {
            if let size = compiler.smallestOversized {
                throw .limitsExceeded([.scriptTooLarge(size: size, limit: compiler.sizeLimit)])
            }
            throw .noNonMalleableCompilation
        }
        let miniscript: Miniscript
        do throws(ParseError) {
            miniscript = try Miniscript(desugared: best.node, context: context)
        } catch {
            throw .invalidMiniscript(error)
        }
        let limits = miniscript.sanityIssues.filter {
            switch $0 {
            case .scriptTooLarge, .tooManyOperations, .tooManyWitnessElements, .stackTooLarge: true
            default: false
            }
        }
        guard limits.isEmpty else { throw .limitsExceeded(limits) }
        return miniscript
    }

    /// Whether every satisfaction needs a signature.
    var isSafe: Bool {
        switch self {
        case .key, .unsatisfiable: true
        case .trivial, .after, .older, .sha256, .hash256, .ripemd160, .hash160: false
        case .and(let x, let y): x.isSafe || y.isSafe
        case .or(_, let x, _, let y): x.isSafe && y.isSafe
        case .thresh(let k, let subs): subs.count { !$0.isSafe } < k
        }
    }
}

/// A port of rust-miniscript's policy compiler (`policy/compiler.rs`).
struct PolicyCompiler {
    init(context: Miniscript.Context) { self.context = context }

    let context: Miniscript.Context
    /// Compilations by policy and probabilities.
    private var cache = [CacheKey: [Candidate]]()
    /// The smallest script left out for exceeding the context's size limit.
    private(set) var smallestOversized: Int?

    private struct CacheKey: Hashable {
        let policy: Policy
        let satisfaction: Double
        let dissatisfaction: Double?
    }

    /// An expression implementing (part of) a policy, with its costs: script size, and the expected witness sizes to
    /// satisfy and dissatisfy it.
    struct Candidate {
        let node: ASTNode
        let properties: MiniscriptProperties
        let size: Int
        /// Whether the script ends with an operation that has a VERIFY form, so `v:` adds nothing.
        let freeVerify: Bool
        let satisfaction: Double
        /// `nil` when it can't be dissatisfied.
        let dissatisfaction: Double?

        /// rust-miniscript's `cost_1d`.
        func cost(_ p: Double, _ q: Double?) -> Double {
            let dissatisfactionCost: Double =
                switch (q, dissatisfaction) {
                case (let q?, let d?): q * d
                case (.some, nil): .infinity
                case (nil, _): 0
                }
            return Double(size) + satisfaction * p + dissatisfactionCost
        }

        /// Whether this candidate can be used wherever `other` can.
        func isSubtype(of other: Candidate) -> Bool {
            properties.type == other.properties.type && properties.mods.isSuperset(of: other.properties.mods)
                && freeVerify == other.freeVerify
        }
    }

    // MARK: Compilations

    /// The cheapest candidate of `type`; with `dissatisfiable`, also `d`, `u` and `e`, as `thresh` subexpressions
    /// need.
    mutating func best(
        _ policy: Policy, type: ExpressionType, satisfaction p: Double, dissatisfaction q: Double?,
        dissatisfiable: Bool = false
    ) -> Candidate? {
        let required: Set<TypeModifier> = dissatisfiable ? [.d, .u, .e] : []
        prepare(CacheKey(policy: policy, satisfaction: p, dissatisfaction: q))
        return compilations(policy, p, q)
            .filter { $0.properties.type == type && $0.properties.mods.isSuperset(of: required) }
            .min { $0.cost(p, q) < $1.cost(p, q) }
    }

    /// Compiles the subproblems of `root` children first, without recursion, so that the recursion of
    /// ``compilations(_:_:_:)`` finds them cached and stays shallow however deep the policy is.
    private mutating func prepare(_ root: CacheKey) {
        guard cache[root] == nil else { return }
        var pending = [(key: root, expanded: false)]
        var seen: Set<CacheKey> = [root]
        while let (key, expanded) = pending.popLast() {
            if expanded {
                _ = compilations(key.policy, key.satisfaction, key.dissatisfaction)
                continue
            }
            pending.append((key, true))
            for sub in subproblems(key) where cache[sub] == nil && seen.insert(sub).inserted {
                pending.append((sub, false))
            }
        }
    }

    /// The compilations that ``compilations(_:_:_:)`` uses to compile `key`.
    private func subproblems(_ key: CacheKey) -> [CacheKey] {
        let p = key.satisfaction
        let q = key.dissatisfaction
        var keys = [CacheKey]()
        func add(_ policy: Policy, _ p: Double, _ q: Double?) {
            keys.append(CacheKey(policy: policy, satisfaction: p, dissatisfaction: q))
        }
        switch key.policy {
        case .and(let x, let y):
            add(x, p, q)
            add(y, p, q)
            add(y, p, nil)
            add(x, p, nil)
        case .or(let v, let x, let w, let y):
            let (lw, rw) = Self.weights(v, w)
            for (a, z, aw, zw) in [(x, y, lw, rw), (y, x, rw, lw)] {
                if case .and(let a0, let a1) = a {
                    let dissatisfied = Self.andorDissatisfaction(zw, p, q)
                    add(a0, aw * p, dissatisfied)
                    add(a1, aw * p, dissatisfied)
                    add(a0, aw * p, nil)
                    add(a1, aw * p, nil)
                    add(z, zw * p, q)
                }
            }
            for d in Self.orDissatisfactions(rw, p, q) { add(x, lw * p, d) }
            for d in Self.orDissatisfactions(lw, p, q) { add(y, rw * p, d) }
        case .thresh(let k, let subs):
            if k == subs.count {
                add(Self.conjunction(subs), p, q)
            } else {
                let (total, dissatisfaction) = Self.threshProbabilities(k, subs.count, p, q)
                for sub in subs { add(sub, total, dissatisfaction) }
            }
        default: break
        }
        if q != nil { add(key.policy, p, nil) }
        return keys
    }

    // The probabilities that the parts of a policy are compiled for.

    private static func weights(_ v: Int, _ w: Int) -> (Double, Double) {
        (Double(v) / Double(v + w), Double(w) / Double(v + w))
    }

    /// For the side of an `or` weighted against `w`: dissatisfied when the other side is satisfied, sometimes, or
    /// never.
    private static func orDissatisfactions(_ w: Double, _ p: Double, _ q: Double?) -> [Double?] {
        [w * p + (q ?? 0), w * p, q, nil]
    }

    private static func andorDissatisfaction(_ w: Double, _ p: Double, _ q: Double?) -> Double { w * p + (q ?? 0) }

    private static func threshProbabilities(_ k: Int, _ n: Int, _ p: Double, _ q: Double?) -> (Double, Double) {
        let fraction = Double(k) / Double(n)
        return (p * fraction, (q ?? 0) + (1 - fraction) * p)
    }

    private static func conjunction(_ subs: [Policy]) -> Policy { subs.dropFirst().reduce(subs[0]) { .and($0, $1) } }

    /// rust-miniscript's `best_compilations`: the candidates for `policy`, satisfied with probability `p` and
    /// dissatisfied with probability `q` (`nil`: never).
    mutating func compilations(_ policy: Policy, _ p: Double, _ q: Double?) -> [Candidate] {
        // Each part of the policy compiles in its own function, so the frames of this recursion stay small.
        let key = CacheKey(policy: policy, satisfaction: p, dissatisfaction: q)
        if let cached = cache[key] { return cached }
        var result =
            switch policy {
            case .and(let x, let y): andCompilations(x, y, p, q)
            case .or(let v, let x, let w, let y): orCompilations(v, x, w, y, p, q)
            case .thresh(let k, let subs): threshCompilations(k, subs, p, q)
            default: leafCompilations(policy, p, q)
            }
        // As rust-miniscript's `insert_best_wrapped`: where it may be dissatisfied, also the wrapped forms of the
        // compilations that never are.
        if q != nil { insertCasts(of: compilations(policy, p, nil), into: &result, p, q) }
        cache[key] = result
        return result
    }

    @inline(never)
    private mutating func insertCasts(
        of candidates: [Candidate], into result: inout [Candidate], _ p: Double, _ q: Double?
    ) {
        for x in candidates {
            for cast in casts(x) { insertWithCasts(cast, into: &result, p, q) }
        }
    }

    @inline(never)
    private mutating func leafCompilations(_ policy: Policy, _ p: Double, _ q: Double?) -> [Candidate] {
        let candidates: [Candidate?] =
            switch policy {
            case .unsatisfiable: [zero]
            case .trivial: [one]
            case .key(let key):
                [
                    leaf(
                        "pk_h", [key], size: 24, satisfaction: signatureSize + Double(keySize),
                        dissatisfaction: 1 + Double(keySize)),
                    leaf("pk_k", [key], size: keySize, satisfaction: signatureSize, dissatisfaction: 1),
                ]
            case .after(let n):
                [leaf("after", ["\(n)"], size: numberSize(n) + 1, satisfaction: 0, dissatisfaction: nil)]
            case .older(let n):
                [leaf("older", ["\(n)"], size: numberSize(n) + 1, satisfaction: 0, dissatisfaction: nil)]
            case .sha256(let h): [leaf("sha256", [h.hex], size: 39, satisfaction: 33, dissatisfaction: 33)]
            case .hash256(let h): [leaf("hash256", [h.hex], size: 39, satisfaction: 33, dissatisfaction: 33)]
            case .ripemd160(let h): [leaf("ripemd160", [h.hex], size: 27, satisfaction: 33, dissatisfaction: 33)]
            case .hash160(let h): [leaf("hash160", [h.hex], size: 27, satisfaction: 33, dissatisfaction: 33)]
            case .and, .or, .thresh: preconditionFailure("not a leaf")
            }
        var result = [Candidate]()
        for candidate in candidates.compactMap(\.self) { insertWithCasts(candidate, into: &result, p, q) }
        return result
    }

    @inline(never)
    private mutating func andCompilations(_ x: Policy, _ y: Policy, _ p: Double, _ q: Double?) -> [Candidate] {
        let left = compilations(x, p, q)
        let right = compilations(y, p, q)
        let rightNever = compilations(y, p, nil)
        let leftNever = compilations(x, p, nil)
        var result = [Candidate]()
        for (a, b) in [(left, right), (right, left)] {
            for l in a { for r in b { insertIfAny(andB(l, r), into: &result, p, q) } }
        }
        for (a, b) in [(left, right), (right, left)] {
            for l in a { for r in b { insertIfAny(andV(l, r), into: &result, p, q) } }
        }
        for (a, b) in [(left, rightNever), (right, leftNever)] {
            for l in a { for r in b { insertIfAny(andor(l, r, zero, 1, 0), into: &result, p, q) } }
        }
        return result
    }

    @inline(never)
    private mutating func orCompilations(
        _ v: Int, _ x: Policy, _ w: Int, _ y: Policy, _ p: Double, _ q: Double?
    ) -> [Candidate] {
        var result = [Candidate]()
        let (lw, rw) = Self.weights(v, w)
        // An `and` on either side can be an `andor`.
        if case .and(let x0, let x1) = x {
            for candidate in andors(x0, x1, y, lw, rw, p, q) { insertIfAny(candidate, into: &result, p, q) }
        }
        if case .and(let y0, let y1) = y {
            for candidate in andors(y0, y1, x, rw, lw, p, q) { insertIfAny(candidate, into: &result, p, q) }
        }
        var l = [[Candidate]]()
        var r = [[Candidate]]()
        for d in Self.orDissatisfactions(rw, p, q) { l.append(compilations(x, lw * p, d)) }
        for d in Self.orDissatisfactions(lw, p, q) { r.append(compilations(y, rw * p, d)) }
        let c = self
        let pairs: [(Int, Int, Bool, (Candidate, Candidate, Double, Double) -> Candidate?)] = [
            (0, 0, false, c.orB), (0, 0, true, c.orB), (0, 2, false, c.orD), (0, 2, true, c.orD),
            (1, 3, false, c.orC), (1, 3, true, c.orC), (2, 3, false, c.orI), (2, 3, true, c.orI),
            (3, 2, false, c.orI), (3, 2, true, c.orI),
        ]
        for (i, j, swapped, make) in pairs {
            let (a, b, ap, bp) = swapped ? (r[i], l[j], rw, lw) : (l[i], r[j], lw, rw)
            for x in a { for z in b { insertIfAny(make(x, z, ap, bp), into: &result, p, q) } }
        }
        return result
    }

    @inline(never)
    private mutating func threshCompilations(_ k: Int, _ subs: [Policy], _ p: Double, _ q: Double?) -> [Candidate] {
        let n = subs.count
        if k == n {
            // As rust-miniscript: the `and`s replace the other compilations.
            return compilations(Self.conjunction(subs), p, q)
        }
        var result = [Candidate]()
        let (total, totalDissatisfaction) = Self.threshProbabilities(k, n, p, q)
        var bs = [Candidate]()
        var ws = [Candidate]()
        for sub in subs {
            guard
                let b = best(
                    sub, type: .B, satisfaction: total, dissatisfaction: totalDissatisfaction, dissatisfiable: true),
                let w = best(
                    sub, type: .W, satisfaction: total, dissatisfaction: totalDissatisfaction, dissatisfiable: true)
            else { break }
            bs.append(b)
            ws.append(w)
        }
        if bs.count == n {
            // The subexpression that costs the least extra as a `B` goes first.
            let extra = (0..<n).map {
                bs[$0].cost(total, totalDissatisfaction) - ws[$0].cost(total, totalDissatisfaction)
            }
            let first = extra.indices.min { extra[$0] < extra[$1] }!
            var ordered = ws
            ordered[first] = bs[first]
            ordered.swapAt(0, first)
            insertIfAny(thresh(k, ordered), into: &result, p, q)
        }
        let keys = subs.compactMap { if case .key(let key) = $0 { key } else { nil } }
        if keys.count == n { insertIfAny(multi(k, keys), into: &result, p, q) }
        return result
    }

    /// Inserts the candidate, if there is one, with its casts.
    private mutating func insertIfAny(
        _ candidate: Candidate?, into result: inout [Candidate], _ p: Double, _ q: Double?
    ) {
        if let candidate { insertWithCasts(candidate, into: &result, p, q) }
    }

    /// An `or` whose `and` side becomes `andor(X,Y,Z)`.
    private mutating func andors(
        _ x0: Policy, _ x1: Policy, _ z: Policy, _ lw: Double, _ rw: Double, _ p: Double, _ q: Double?
    ) -> [Candidate?] {
        var andors = [Candidate?]()
        let dissatisfied = Self.andorDissatisfaction(rw, p, q)
        let a1 = compilations(x0, lw * p, dissatisfied)
        let b1 = compilations(x1, lw * p, dissatisfied)
        let a2 = compilations(x0, lw * p, nil)
        let b2 = compilations(x1, lw * p, nil)
        let c = compilations(z, rw * p, q)
        for (xs, ys) in [(a1, b2), (b1, a2)] {
            for x in xs { for y in ys { for zz in c { andors.append(andor(x, y, zz, lw, rw)) } } }
        }
        return andors
    }

    /// Inserts the candidate unless a candidate as useful costs no more, then everything its wrappers make of it.
    private mutating func insertWithCasts(
        _ candidate: Candidate, into result: inout [Candidate], _ p: Double, _ q: Double?
    ) {
        var pending = [candidate]
        while let next = pending.popLast() {
            if insert(next, into: &result, p, q) { pending += casts(next) }
        }
    }

    /// rust-miniscript's `insert_elem`, with dominance pruning.
    private mutating func insert(
        _ candidate: Candidate, into result: inout [Candidate], _ p: Double, _ q: Double?
    ) -> Bool {
        guard candidate.properties.isNonMalleable else { return false }
        guard candidate.size <= sizeLimit else {
            smallestOversized = min(smallestOversized ?? .max, candidate.size)
            return false
        }
        let cost = candidate.cost(p, q)
        if result.contains(where: { $0.isSubtype(of: candidate) && $0.cost(p, q) <= cost }) { return false }
        result.removeAll { candidate.isSubtype(of: $0) && $0.cost(p, q) >= cost }
        result.append(candidate)
        return true
    }

    var sizeLimit: Int {
        context == .p2wsh ? MiniscriptProperties.maxP2WSHScriptSize : MiniscriptProperties.maxTapscriptSize
    }

    // MARK: Fragments

    /// A signature with its length prefix and sighash byte, as rust-miniscript counts it.
    private var signatureSize: Double { context == .p2wsh ? 73 : 66 }
    /// A key push.
    private var keySize: Int { context == .p2wsh ? 34 : 33 }

    private func numberSize(_ n: Int) -> Int {
        if n <= 16 { return 1 }
        var bytes = 0
        var rest = n
        while rest > 0 {
            bytes += 1
            rest >>= 8
        }
        // A set top bit would make it negative: one more byte.
        if (n >> (8 * (bytes - 1))) & 0x80 != 0 { bytes += 1 }
        return 1 + bytes
    }

    private func make(
        _ node: ASTNode, _ children: [Candidate], size: Int, freeVerify: Bool, satisfaction: Double,
        dissatisfaction: Double?
    ) -> Candidate? {
        guard let properties = try? ASTNode.nodeProperties(node, children.map(\.properties), context: context) else {
            return nil
        }
        return Candidate(
            node: node, properties: properties, size: size, freeVerify: freeVerify, satisfaction: satisfaction,
            dissatisfaction: dissatisfaction)
    }

    private func argument(_ value: String) -> Candidate {
        Candidate(
            node: .arg(value), properties: .constant, size: 0, freeVerify: false, satisfaction: 0, dissatisfaction: nil)
    }

    private func leaf(_ name: String, _ args: [String], size: Int, satisfaction: Double, dissatisfaction: Double?)
        -> Candidate?
    {
        let freeVerify = ["sha256", "hash256", "ripemd160", "hash160"].contains(name)
        return make(
            .fragment(name, args.map { .arg($0) }), args.map(argument), size: size, freeVerify: freeVerify,
            satisfaction: satisfaction, dissatisfaction: dissatisfaction)
    }

    private var zero: Candidate {
        Candidate(
            node: .arg("0"), properties: .zero, size: 1, freeVerify: false, satisfaction: .greatestFiniteMagnitude,
            dissatisfaction: 0)
    }

    private var one: Candidate {
        Candidate(node: .arg("1"), properties: .one, size: 1, freeVerify: false, satisfaction: 0, dissatisfaction: nil)
    }

    private func fragment(
        _ name: String, _ children: [Candidate], extra: Int, freeVerify: Bool = false, satisfaction: Double,
        dissatisfaction: Double?
    ) -> Candidate? {
        make(
            .fragment(name, children.map(\.node)), children, size: children.reduce(extra) { $0 + $1.size },
            freeVerify: freeVerify, satisfaction: satisfaction, dissatisfaction: dissatisfaction)
    }

    private func sum(_ a: Double?, _ b: Double?) -> Double? {
        guard let a, let b else { return nil }
        return a + b
    }

    private func andB(_ x: Candidate, _ y: Candidate) -> Candidate? {
        fragment(
            "and_b", [x, y], extra: 1, satisfaction: x.satisfaction + y.satisfaction,
            dissatisfaction: sum(x.dissatisfaction, y.dissatisfaction))
    }

    private func andV(_ x: Candidate, _ y: Candidate) -> Candidate? {
        fragment(
            "and_v", [x, y], extra: 0, freeVerify: y.freeVerify, satisfaction: x.satisfaction + y.satisfaction,
            dissatisfaction: nil)
    }

    /// `andor(X,Y,Z)`, with the probabilities of the `X and Y` and `Z` branches; `and_n(X,Y)` is `andor(X,Y,0)`.
    private func andor(_ x: Candidate, _ y: Candidate, _ z: Candidate, _ lp: Double, _ rp: Double) -> Candidate? {
        guard let xd = x.dissatisfaction else { return nil }
        let satisfaction =
            z.node.isZero
            ? x.satisfaction + y.satisfaction : lp * (x.satisfaction + y.satisfaction) + rp * (xd + z.satisfaction)
        let dissatisfaction = z.node.isZero ? xd : z.dissatisfaction.map { xd + $0 }
        return fragment("andor", [x, y, z], extra: 3, satisfaction: satisfaction, dissatisfaction: dissatisfaction)
    }

    private func orB(_ x: Candidate, _ z: Candidate, _ lp: Double, _ rp: Double) -> Candidate? {
        guard let xd = x.dissatisfaction, let zd = z.dissatisfaction else { return nil }
        return fragment(
            "or_b", [x, z], extra: 1, satisfaction: lp * (x.satisfaction + zd) + rp * (z.satisfaction + xd),
            dissatisfaction: xd + zd)
    }

    private func orD(_ x: Candidate, _ z: Candidate, _ lp: Double, _ rp: Double) -> Candidate? {
        guard let xd = x.dissatisfaction else { return nil }
        return fragment(
            "or_d", [x, z], extra: 3, satisfaction: lp * x.satisfaction + rp * (z.satisfaction + xd),
            dissatisfaction: z.dissatisfaction.map { xd + $0 })
    }

    private func orC(_ x: Candidate, _ z: Candidate, _ lp: Double, _ rp: Double) -> Candidate? {
        guard let xd = x.dissatisfaction else { return nil }
        return fragment(
            "or_c", [x, z], extra: 2, satisfaction: lp * x.satisfaction + rp * (z.satisfaction + xd),
            dissatisfaction: nil)
    }

    private func orI(_ x: Candidate, _ z: Candidate, _ lp: Double, _ rp: Double) -> Candidate? {
        let dissatisfaction: Double? =
            switch (x.dissatisfaction, z.dissatisfaction) {
            case (let xd?, let zd?): min(2 + xd, 1 + zd)
            case (let xd?, nil): 2 + xd
            case (nil, let zd?): 1 + zd
            case (nil, nil): nil
            }
        return fragment(
            "or_i", [x, z], extra: 3, satisfaction: lp * (2 + x.satisfaction) + rp * (1 + z.satisfaction),
            dissatisfaction: dissatisfaction)
    }

    private func thresh(_ k: Int, _ subs: [Candidate]) -> Candidate? {
        let dissatisfactions = subs.compactMap(\.dissatisfaction)
        guard dissatisfactions.count == subs.count else { return nil }
        let fraction = Double(k) / Double(subs.count)
        let sumDissatisfaction = dissatisfactions.reduce(0, +)
        let satisfaction = subs.reduce(0) { $0 + $1.satisfaction } * fraction + sumDissatisfaction * (1 - fraction)
        return fragment(
            "thresh", [argument("\(k)")] + subs, extra: subs.count - 1 + numberSize(k) + 1, freeVerify: true,
            satisfaction: satisfaction, dissatisfaction: sumDissatisfaction)
    }

    private func multi(_ k: Int, _ keys: [String]) -> Candidate? {
        let n = keys.count
        let args = [argument("\(k)")] + keys.map(argument)
        switch context {
        case .p2wsh:
            guard n <= 20 else { return nil }
            return make(
                .fragment("multi", args.map(\.node)), args, size: numberSize(k) + n * 34 + numberSize(n) + 1,
                freeVerify: true, satisfaction: 1 + 73 * Double(k), dissatisfaction: Double(k + 1))
        case .tapscript:
            return make(
                .fragment("multi_a", args.map(\.node)), args, size: n * 33 + n + numberSize(k) + 1, freeVerify: true,
                satisfaction: 66 * Double(k) + Double(n - k), dissatisfaction: Double(n))
        }
    }

    // MARK: Casts

    /// The wrappers rust-miniscript tries, in its order: `c:`, `d:`, `l:`, `u:`, `v:`, `j:`, `t:`, `s:`, `a:`, `n:`.
    private func casts(_ x: Candidate) -> [Candidate] {
        func wrap(_ name: String, extra: Int, freeVerify: Bool = false, satisfaction: Double, dissatisfaction: Double?)
            -> Candidate?
        {
            make(
                .wrapper(name, x.node), [x], size: x.size + extra, freeVerify: freeVerify, satisfaction: satisfaction,
                dissatisfaction: dissatisfaction)
        }
        return [
            wrap("c", extra: 1, freeVerify: true, satisfaction: x.satisfaction, dissatisfaction: x.dissatisfaction),
            wrap("d", extra: 3, satisfaction: 2 + x.satisfaction, dissatisfaction: 1),
            // l:X = or_i(0,X), u:X = or_i(X,0).
            fragment("or_i", [zero, x], extra: 3, satisfaction: 1 + x.satisfaction, dissatisfaction: 2),
            fragment("or_i", [x, zero], extra: 3, satisfaction: 2 + x.satisfaction, dissatisfaction: 1),
            wrap("v", extra: x.freeVerify ? 0 : 1, satisfaction: x.satisfaction, dissatisfaction: nil),
            wrap("j", extra: 4, satisfaction: x.satisfaction, dissatisfaction: 1),
            // t:X = and_v(X,1).
            fragment("and_v", [x, one], extra: 0, satisfaction: x.satisfaction, dissatisfaction: nil),
            wrap(
                "s", extra: 1, freeVerify: x.freeVerify, satisfaction: x.satisfaction,
                dissatisfaction: x.dissatisfaction),
            wrap("a", extra: 2, satisfaction: x.satisfaction, dissatisfaction: x.dissatisfaction),
            wrap("n", extra: 1, satisfaction: x.satisfaction, dissatisfaction: x.dissatisfaction),
        ].compactMap { $0 }
    }
}

extension ASTNode {
    fileprivate var isZero: Bool { if case .arg("0") = self { true } else { false } }
}
