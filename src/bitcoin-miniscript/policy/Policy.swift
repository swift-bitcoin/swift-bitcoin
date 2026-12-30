import BitcoinCrypto
public import BitcoinMiniscriptCore

private typealias Timelocks = MiniscriptProperties.Timelocks

/// A spending policy, the input of the policy compiler: who can spend and when, with the likelihood of each branch of
/// an `or`, but no encoding.
///
/// The syntax is that of rust-miniscript's concrete policies (and the
/// [Miniscript reference page](https://bitcoin.sipa.be/miniscript/)): `pk(K)`, `after(n)`, `older(n)`,
/// `sha256(H)`, `hash256(H)`, `ripemd160(H)`, `hash160(H)`, `and(X,Y)`, `or(X,Y)` with optional weights as in
/// `or(99@X,1@Y)`, `thresh(k,X1,…,Xn)`, `UNSATISFIABLE` and `TRIVIAL`. Keys are written as they will appear in
/// the compiled Miniscript: hex, compressed for P2WSH and x-only for Tapscript.
public indirect enum Policy: Hashable, Sendable, CustomStringConvertible {
    /// `UNSATISFIABLE`: nothing can spend.
    case unsatisfiable
    /// `TRIVIAL`: anyone can spend.
    case trivial
    /// `pk(K)`: a signature by the key, written in hex as it appears in the compiled Miniscript.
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
    /// `and(X,Y)`: both policies.
    case and(Policy, Policy)
    /// Either policy, with relative weights: the probabilities that each is the one used to spend.
    case or(Int, Policy, Int, Policy)
    /// `thresh(k,X1,…,Xn)`: at least `k` of the policies.
    case thresh(Int, [Policy])

    /// `or(X,Y)` with equal weights.
    public static func or(_ x: Policy, _ y: Policy) -> Policy { .or(1, x, 1, y) }

    /// Parses and validates a policy.
    public init(_ source: String) throws(PolicyError) {
        var parser = PolicyParser(Array(source.unicodeScalars.filter { !$0.properties.isWhitespace }))
        self = try parser.policy(depth: 0)
        guard parser.atEnd else { throw .invalidSyntax }
        try validate()
    }

    /// The checks rust-miniscript makes when parsing: valid arguments, and no satisfaction that needs both a height-
    /// and a time-based timelock of the same kind.
    func validate() throws(PolicyError) {
        var mixing = false
        _ = timelocks(&mixing)
        if mixing { throw .timelockMixing }
    }

    /// The timelocks any satisfaction may need, and whether a single one needs incompatible ones.
    private func timelocks(_ mixing: inout Bool) -> Timelocks {
        func together(_ locks: [Timelocks]) -> Timelocks {
            let all = locks.reduce(Timelocks()) { $0.union($1) }
            if all.isSuperset(of: [.olderHeight, .olderTime]) || all.isSuperset(of: [.afterHeight, .afterTime]) {
                mixing = true
            }
            return all
        }
        switch self {
        case .after(let n): return n < MiniscriptProperties.locktimeThreshold ? .afterHeight : .afterTime
        case .older(let n): return n & MiniscriptProperties.sequenceLocktimeTypeFlag == 0 ? .olderHeight : .olderTime
        case .and(let x, let y): return together([x.timelocks(&mixing), y.timelocks(&mixing)])
        case .or(_, let x, _, let y): return x.timelocks(&mixing).union(y.timelocks(&mixing))
        case .thresh(let k, let subs):
            let locks = subs.map { $0.timelocks(&mixing) }
            return k > 1 ? together(locks) : locks.reduce(Timelocks()) { $0.union($1) }
        default: return []
        }
    }

    /// The policy in the policy language, with the weights of `or`s that aren't equal.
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
        case .and(let x, let y): "and(\(x),\(y))"
        case .or(let v, let x, let w, let y): v == 1 && w == 1 ? "or(\(x),\(y))" : "or(\(v)@\(x),\(w)@\(y))"
        case .thresh(let k, let subs): "thresh(\(k),\(subs.map(\.description).joined(separator: ",")))"
        }
    }

    /// Every key, as written, duplicates included.
    public var keys: [String] {
        switch self {
        case .key(let key): [key]
        case .and(let x, let y), .or(_, let x, _, let y): x.keys + y.keys
        case .thresh(_, let subs): subs.flatMap(\.keys)
        default: []
        }
    }
}

/// Why a policy couldn't be parsed, compiled or lifted.
public enum PolicyError: Error, Equatable, Sendable {
    /// Malformed source: unknown fragments, wrong argument counts, unbalanced parentheses.
    case invalidSyntax
    /// An argument out of range: a timelock outside `1..<2^31`, a hash of the wrong length, a weight of 0, or a
    /// `thresh` with `k` outside `1...n`.
    case invalidArgument
    /// Some satisfaction would need both a height- and a time-based timelock of the same kind.
    case timelockMixing
    /// The same key appears more than once (compiling).
    case duplicateKey
    /// The policy can be satisfied without a signature (compiling).
    case noSignatureRequired
    /// No non-malleable Miniscript expression implements the policy (compiling).
    case noNonMalleableCompilation
    /// Every compilation exceeds a resource limit of the script context (compiling).
    case limitsExceeded([SanityIssue])
    /// The compiled expression doesn't parse, for example because of a key that isn't valid hex in the context.
    case invalidMiniscript(ParseError)
    /// The policy nests more than 256 levels.
    case tooDeep
    /// Lifting an expression with `expr_raw_pkh`, whose key isn't known.
    case rawKeyHash
}

/// A recursive descent parser, limited in depth: policies are small, and the compiler is exponential in depth anyway.
struct PolicyParser {
    /// On WebAssembly the call stack is too small to hold 256 nested parses — nor to then print one that deep: the
    /// limit there is lower, deep enough for any real policy, so parsing a too-deep one still fails with
    /// ``PolicyError/tooDeep`` instead of trapping.
    static let maxDepth: Int = {
        #if arch(wasm32)
            32
        #else
            256
        #endif
    }()

    init(_ characters: [Unicode.Scalar]) { self.characters = characters }

    private let characters: [Unicode.Scalar]
    private var position = 0

    var atEnd: Bool { position == characters.count }

    private mutating func name() -> String {
        var name = ""
        while position < characters.count, characters[position] != "(", characters[position] != ")",
            characters[position] != ",", characters[position] != "@"
        {
            name.unicodeScalars.append(characters[position])
            position += 1
        }
        return name
    }

    private mutating func expect(_ character: Unicode.Scalar) throws(PolicyError) {
        guard position < characters.count, characters[position] == character else { throw .invalidSyntax }
        position += 1
    }

    private mutating func peek(_ character: Unicode.Scalar) -> Bool {
        position < characters.count && characters[position] == character
    }

    /// `name(argument)` for fragments taking a single non-policy argument.
    private mutating func argument() throws(PolicyError) -> String {
        try expect("(")
        let argument = name()
        try expect(")")
        guard !argument.isEmpty else { throw .invalidSyntax }
        return argument
    }

    mutating func policy(depth: Int) throws(PolicyError) -> Policy {
        guard depth < Self.maxDepth else { throw .tooDeep }
        let fragment = name()
        switch fragment {
        case "and":
            try expect("(")
            let x = try policy(depth: depth + 1)
            try expect(",")
            let y = try policy(depth: depth + 1)
            try expect(")")
            return .and(x, y)
        case "or":
            try expect("(")
            let (v, x) = try weighted(depth: depth + 1)
            try expect(",")
            let (w, y) = try weighted(depth: depth + 1)
            try expect(")")
            return .or(v, x, w, y)
        case "thresh":
            try expect("(")
            guard let k = Int(name()) else { throw .invalidSyntax }
            var subs = [Policy]()
            while peek(",") {
                position += 1
                subs.append(try policy(depth: depth + 1))
            }
            try expect(")")
            guard k >= 1, k <= subs.count else { throw .invalidArgument }
            return .thresh(k, subs)
        default:
            return try leaf(fragment)
        }
    }

    /// The fragments without subpolicies, out of the frames of the recursion.
    @inline(never)
    private mutating func leaf(_ fragment: String) throws(PolicyError) -> Policy {
        func number(_ text: String) throws(PolicyError) -> Int {
            guard let n = Int(text), MiniscriptProperties.timelockRange.contains(n) else { throw .invalidArgument }
            return n
        }
        func hash(_ text: String, _ length: Int) throws(PolicyError) -> [UInt8] {
            guard let bytes = [UInt8](hex: text), bytes.count == length else { throw .invalidArgument }
            return bytes
        }
        switch fragment {
        case "UNSATISFIABLE": return .unsatisfiable
        case "TRIVIAL": return .trivial
        case "pk": return .key(try argument())
        case "after": return .after(try number(try argument()))
        case "older": return .older(try number(try argument()))
        case "sha256": return .sha256(try hash(try argument(), 32))
        case "hash256": return .hash256(try hash(try argument(), 32))
        case "ripemd160": return .ripemd160(try hash(try argument(), 20))
        case "hash160": return .hash160(try hash(try argument(), 20))
        default: throw .invalidSyntax
        }
    }

    /// `[w@]policy`, weight 1 when omitted.
    private mutating func weighted(depth: Int) throws(PolicyError) -> (Int, Policy) {
        let start = position
        let prefix = name()
        if peek("@") {
            position += 1
            guard let weight = Int(prefix), weight > 0 else { throw .invalidArgument }
            return (weight, try policy(depth: depth))
        }
        position = start
        return (1, try policy(depth: depth))
    }
}
