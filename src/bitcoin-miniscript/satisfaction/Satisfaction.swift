import BitcoinCrypto
import BitcoinMiniscriptCore

/// A witness that satisfies a Miniscript expression.
public struct Satisfaction: Equatable, Sendable {
    /// The witness stack elements, bottom first, as they are serialized in the witness. Append the witness script
    /// (P2WSH), or the leaf script and control block (Tapscript).
    public let witness: [[UInt8]]
    /// `false` when the witness includes ``Availability/maybe(_:)`` placeholders, so it only gives the witness size.
    public let isComplete: Bool
    /// Whether a third party could change the witness into another valid one. Only returned when malleable
    /// satisfactions are allowed.
    public let isMalleable: Bool
    /// Whether the witness includes a signature.
    public let hasSignature: Bool

    /// The size of the witness elements as serialized, in bytes.
    public var size: Int { witness.reduce(0) { $0 + Candidate.serializedSize($1) } }
}

/// Why no satisfaction was produced.
public enum SatisfactionError: Error, Equatable, Sendable {
    /// The satisfier lacks signatures, preimages or timelocks the expression needs.
    case unavailable
    /// Every available satisfaction could be changed by a third party, or needs no signature (so anyone could
    /// produce it). Pass `allowMalleable: true` to get one anyway.
    case malleable
}

/// A candidate witness for a satisfaction or dissatisfaction, with the facts the satisfaction algorithm chooses by.
/// See Bitcoin Core's `InputStack`.
struct Candidate {
    enum Status: Comparable { case no, maybe, yes }

    var status = Status.yes
    var hasSignature = false
    var isMalleable = false
    /// Size of the serialized elements.
    var size = 0
    /// Elements, bottom first.
    var stack = [[UInt8]]()

    init() {}

    init(_ element: [UInt8]) {
        stack = [element]
        size = Self.serializedSize(element)
    }

    static func serializedSize(_ element: [UInt8]) -> Int {
        let n = element.count
        return n + (n < 0xfd ? 1 : n <= 0xffff ? 3 : 5)
    }

    /// No elements.
    static let empty = Candidate()
    /// Impossible.
    static let invalid = Candidate().with(status: .no)
    /// An empty element (false).
    static let zero = Candidate([])
    /// A 1 element (true).
    static let one = Candidate([1])
    /// 32 zero bytes, which dissatisfy a hash fragment. Malleable: any non-preimage would do.
    static let zero32 = Candidate([UInt8](repeating: 0, count: 32)).malleable()

    init<Value>(_ availability: Availability<Value>, element: (Value) -> [UInt8]) {
        switch availability {
        case .available(let value): self.init(element(value))
        case .maybe(let value): self = Candidate(element(value)).with(status: .maybe)
        case .unavailable: self = .invalid
        }
    }

    func with(status: Status) -> Self {
        var copy = self
        copy.status = status
        return copy
    }

    func signed() -> Self {
        var copy = self
        copy.hasSignature = true
        return copy
    }

    func malleable(_ isMalleable: Bool = true) -> Self {
        var copy = self
        copy.isMalleable = copy.isMalleable || isMalleable
        return copy
    }

    /// `self`, with `top` on top of it.
    static func + (bottom: Self, top: Self) -> Self {
        var result = Candidate()
        result.status = min(bottom.status, top.status)
        guard result.status != .no else { return .invalid }
        result.hasSignature = bottom.hasSignature || top.hasSignature
        result.isMalleable = bottom.isMalleable || top.isMalleable
        result.size = bottom.size + top.size
        result.stack = bottom.stack + top.stack
        return result
    }

    /// The better of two alternatives, as a non-malleable satisfier chooses: it must avoid alternatives without a
    /// signature (a third party could use them instead), then prefers non-malleable, available and smaller ones.
    static func | (a: Self, b: Self) -> Self {
        var (a, b) = (a, b)
        if a.status == .no { return b }
        if b.status == .no { return a }
        // If only one of them needs a signature, the other is always available to third parties: choose it.
        if !a.hasSignature && b.hasSignature { return a }
        if !b.hasSignature && a.hasSignature { return b }
        if !a.hasSignature && !b.hasSignature {
            // Without signatures, a third party can pick either: the result is malleable.
            a.isMalleable = true
            b.isMalleable = true
        } else {
            if b.isMalleable && !a.isMalleable { return a }
            if a.isMalleable && !b.isMalleable { return b }
        }
        switch (a.status, b.status) {
        case (.yes, .yes): return a.size <= b.size ? a : b
        // Between possible ones, assume the larger, for size estimates.
        case (.maybe, .maybe): return a.size >= b.size ? a : b
        case (.yes, _): return a
        default: return b
        }
    }
}

extension ASTNode {
    /// The best satisfaction and dissatisfaction of this desugared, type-checked expression.
    ///
    /// The algorithm is the one of the Miniscript specification, as implemented by Bitcoin Core (`ProduceInput`).
    func satisfaction(
        with satisfier: some MiniscriptSatisfier, in context: Miniscript.Context, allowMalleable: Bool
    ) throws(SatisfactionError) -> Satisfaction {
        // Every expression here has passed type checking, so arguments are well formed.
        let (_, sat) = try! fold { (node, children: [(dsat: Candidate, sat: Candidate)]) throws(ParseError) in
            Self.candidates(node, children, satisfier, context)
        }
        guard sat.status != .no else { throw .unavailable }
        if !allowMalleable && (sat.isMalleable || !sat.hasSignature) { throw .malleable }
        return Satisfaction(
            witness: sat.stack, isComplete: sat.status == .yes, isMalleable: sat.isMalleable,
            hasSignature: sat.hasSignature)
    }

    private static func candidates(
        _ node: ASTNode, _ children: [(dsat: Candidate, sat: Candidate)], _ satisfier: some MiniscriptSatisfier,
        _ context: Miniscript.Context
    ) -> (dsat: Candidate, sat: Candidate) {
        func key(_ arg: ASTNode) -> PublicKey {
            guard case .arg(let hex) = arg, let key = [UInt8](hex: hex).flatMap(context.key) else {
                preconditionFailure()
            }
            return key
        }
        func number(_ arg: ASTNode) -> Int {
            guard case .arg(let value) = arg, let n = Int(value) else { preconditionFailure() }
            return n
        }
        func signature(_ key: PublicKey) -> Candidate {
            Candidate(satisfier.signature(for: key, in: context)) { $0 }.signed()
        }

        switch node {
        case .arg("0"): return (.empty, .invalid)
        case .arg("1"): return (.invalid, .empty)
        case .arg: return (.invalid, .invalid) // A key, hash or number: not an expression.

        case .wrapper(let name, _):
            let x = children[0]
            switch name {
            case "a", "s", "c", "n": return x
            case "d": return (.zero, x.sat + .one)
            case "v": return (.invalid, x.sat)
            case "j":
                // A dissatisfaction of X with a nonzero top element would be another dissatisfaction; assume one
                // exists whenever X can be dissatisfied without a signature.
                return (Candidate.zero.malleable(x.dsat.status != .no && !x.dsat.hasSignature), x.sat)
            default: preconditionFailure()
            }

        case .fragment(let name, let args):
            switch name {
            case "pk_k":
                return (.zero, signature(key(args[0])))
            case "pk_h":
                let key = key(args[0])
                let keyData = Candidate(context.keyData(key))
                return (.zero + keyData, signature(key) + keyData)
            case "expr_raw_pk_h":
                // Both need the key, which only the satisfier can find from its hash.
                guard case .arg(let hex) = args[0], let hash = [UInt8](hex: hex),
                    let key = satisfier.publicKey(forKeyHash: hash, in: context)
                else { return (.invalid, .invalid) }
                let keyData = Candidate(context.keyData(key))
                return (.zero + keyData, signature(key) + keyData)
            case "older":
                return (.invalid, satisfier.checkOlder(number(args[0])) ? .empty : .invalid)
            case "after":
                return (.invalid, satisfier.checkAfter(number(args[0])) ? .empty : .invalid)
            case "sha256", "hash256", "ripemd160", "hash160":
                let function: HashFunction =
                    switch name {
                    case "sha256": .sha256
                    case "hash256": .hash256
                    case "ripemd160": .ripemd160
                    default: .hash160
                    }
                guard case .arg(let hex) = args[0], let hash = [UInt8](hex: hex) else { preconditionFailure() }
                return (.zero32, Candidate(satisfier.preimage(for: hash, function)) { $0 })

            case "and_v":
                let (x, y) = (children[0], children[1])
                return (y.dsat + x.sat, y.sat + x.sat)
            case "and_b":
                let (x, y) = (children[0], children[1])
                return (
                    (y.dsat + x.dsat) | (y.sat + x.dsat).malleable() | (y.dsat + x.sat).malleable(),
                    y.sat + x.sat
                )
            case "or_b":
                let (x, z) = (children[0], children[1])
                // Satisfying both is overcomplete: a third party could dissatisfy either.
                return (z.dsat + x.dsat, (z.dsat + x.sat) | (z.sat + x.dsat) | (z.sat + x.sat).malleable())
            case "or_c":
                let (x, z) = (children[0], children[1])
                return (.invalid, x.sat | (z.sat + x.dsat))
            case "or_d":
                let (x, z) = (children[0], children[1])
                return (z.dsat + x.dsat, x.sat | (z.sat + x.dsat))
            case "or_i":
                let (x, z) = (children[0], children[1])
                return ((x.dsat + .one) | (z.dsat + .zero), (x.sat + .one) | (z.sat + .zero))
            case "andor":
                let (x, y, z) = (children[0], children[1], children[2])
                return ((y.dsat + x.sat) | (z.dsat + x.dsat), (y.sat + x.sat) | (z.sat + x.dsat))

            case "thresh":
                let k = number(args[0])
                let subs = children.dropFirst()
                // sats[j]: the best way to satisfy exactly j of the subexpressions so far (from the last one, which is
                // deepest in the stack) and dissatisfy the others.
                var sats = [Candidate.empty]
                for sub in subs.reversed() {
                    var next = [sats[0] + sub.dsat]
                    for j in 1..<sats.count { next.append((sats[j] + sub.dsat) | (sats[j - 1] + sub.sat)) }
                    next.append(sats[sats.count - 1] + sub.sat)
                    sats = next
                }
                // Dissatisfying all is the canonical dissatisfaction; satisfying some number other than k is
                // malleable by definition.
                var dsat = Candidate.invalid
                for (j, candidate) in sats.enumerated() where j != k {
                    dsat = dsat | (j == 0 ? candidate : candidate.malleable())
                }
                return (dsat, sats[k])

            case "multi":
                let k = number(args[0])
                // CHECKMULTISIG pops one element too many: an empty dummy at the bottom. Signatures follow the
                // order of the keys.
                var sats = [Candidate.zero]
                for keyArg in args.dropFirst() {
                    let sig = signature(key(keyArg))
                    var next = [sats[0]]
                    for j in 1..<sats.count { next.append(sats[j] | (sats[j - 1] + sig)) }
                    next.append(sats[sats.count - 1] + sig)
                    sats = next
                }
                var dsat = Candidate.zero
                for _ in 0..<k { dsat = dsat + .zero }
                return (dsat, sats[k])
            case "multi_a":
                let k = number(args[0])
                // The signature for the first key is on top: build from the last key up. Keys without a signature
                // get an empty element.
                var sats = [Candidate.empty]
                for keyArg in args.dropFirst().reversed() {
                    let sig = signature(key(keyArg))
                    var next = [sats[0] + .zero]
                    for j in 1..<sats.count { next.append((sats[j] + .zero) | (sats[j - 1] + sig)) }
                    next.append(sats[sats.count - 1] + sig)
                    sats = next
                }
                return (sats[0], sats[k])
            default:
                preconditionFailure()
            }
        }
    }
}
