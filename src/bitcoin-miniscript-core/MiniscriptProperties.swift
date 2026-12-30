/// The type and properties of a Miniscript expression, as defined by the Miniscript type system.
///
/// The rules live here and only here: both ``Miniscript`` (parsing) and the DSL (``MiniscriptExp/properties``) derive
/// properties through the static functions below.
public struct MiniscriptProperties: Equatable, Sendable {
    package init(
        _ type: ExpressionType, _ mods: Set<TypeModifier>, nonMalleable: Bool = true,
        satisfaction: SatisfactionCost?, dissatisfaction: SatisfactionCost?,
        timelocks: Timelocks = [], noTimelockMixing: Bool = true
    ) {
        self.type = type
        self.mods = mods
        self.isNonMalleable = nonMalleable
        self.satisfaction = satisfaction
        self.dissatisfaction = dissatisfaction
        self.timelocks = timelocks
        self.noTimelockMixing = noTimelockMixing
    }

    public let type: ExpressionType
    /// Correctness (`z`, `o`, `n`, `d`, `u`) and malleability (`s`, `f`, `e`) properties.
    public let mods: Set<TypeModifier>

    /// "m" Non-malleable: a non-malleable satisfaction exists for every combination of available signatures,
    /// preimages and timelocks. Third parties can't turn it into another valid satisfaction.
    public let isNonMalleable: Bool

    /// "s" Every satisfaction requires a signature. Without it, anyone who learns the preimages, or waits out the
    /// timelocks, can spend.
    public var needsSignature: Bool { has(.s) }

    /// Worst-case cost of satisfying the expression; `nil` when it can't be satisfied.
    package let satisfaction: SatisfactionCost?
    /// Worst-case cost of the dissatisfactions the type system relies on; `nil` when there are none.
    package let dissatisfaction: SatisfactionCost?

    /// Kinds of timelocks used anywhere in the expression.
    package let timelocks: Timelocks
    package let noTimelockMixing: Bool

    /// "k" No timelock mixing. No single satisfaction of this expression requires both a height-based and a time-based timelock of the same kind (relative or absolute). Mixing is only illegal within `and` combinators and `thresh` with `k >= 2`; `or` branches may use different kinds. If the miniscript does not have the "k" property, the miniscript template will not match the user expectation of the corresponding spending policy.
    public var k: Bool { noTimelockMixing }

    package func has(_ mod: TypeModifier) -> Bool { mods.contains(mod) }

    package struct Timelocks: OptionSet, Sendable {
        package let rawValue: UInt8
        package init(rawValue: UInt8) { self.rawValue = rawValue }
        package static let olderHeight = Self(rawValue: 1 << 0)
        package static let olderTime = Self(rawValue: 1 << 1)
        package static let afterHeight = Self(rawValue: 1 << 2)
        package static let afterTime = Self(rawValue: 1 << 3)

        /// Whether satisfying both together would mix height- and time-based locks of the same kind.
        package func conflict(with other: Self) -> Bool {
            (contains(.olderHeight) && other.contains(.olderTime))
                || (contains(.olderTime) && other.contains(.olderHeight))
                || (contains(.afterHeight) && other.contains(.afterTime))
                || (contains(.afterTime) && other.contains(.afterHeight))
        }
    }
}

// MARK: - Rules

// Each rule gives the expression's correctness properties and malleability properties (both from the Miniscript
// specification's tables, malleability rules as in Bitcoin Core), and its worst-case satisfaction and
// dissatisfaction costs, following the script the fragment compiles to. In the cost comments, the effect of each
// operation on the stack is written in brackets: `DUP [+1]`.

extension MiniscriptProperties {
    /// Valid values of `n` in `older(n)` and `after(n)`: `1 ≤ n < 2³¹`, i.e. up to `2³¹ − 1` inclusive.
    ///
    /// A closed range, so the limit fits every platform's `Int`: the exclusive bound `2³¹` would not fit
    /// WebAssembly's 32-bit one, and the top value has to stay in range there.
    public static let timelockRange = 1 ... timelockUpperBound
    /// `2³¹ − 1`, the largest valid `n`.
    package static let timelockUpperBound: Int = 0x7fff_ffff
    /// Maximum number of keys in `multi` (`CHECKMULTISIG` limit).
    public static let maxMultiKeys = 20
    /// BIP 68: set in `older(n)` for time-based relative locks.
    package static let sequenceLocktimeTypeFlag = 1 << 22
    /// `after(n)` values from this one on are UNIX timestamps (`LOCKTIME_THRESHOLD`).
    package static let locktimeThreshold = 500_000_000

    private typealias Cost = SatisfactionCost

    /// A non-expression argument such as a key, hash or number.
    package static let constant = Self(.constant, [], satisfaction: nil, dissatisfaction: nil)

    // Serialized witness element sizes, length prefix included.
    /// An empty element.
    private static let emptySize = 1
    /// The element `1`.
    private static let oneSize = 2
    /// The largest signature: DER-encoded ECDSA with a sighash byte in P2WSH, Schnorr with a sighash byte in Tapscript.
    private static func signatureSize(_ context: MiniscriptContext) -> Int { context == .tapscript ? 1 + 65 : 1 + 72 }
    /// A public key: compressed in P2WSH, x-only in Tapscript.
    private static func keySize(_ context: MiniscriptContext) -> Int { context == .tapscript ? 1 + 32 : 1 + 33 }

    // MARK: Leaves

    /// `0`: `0 [+1]`. Never satisfied; dissatisfied with nothing.
    package static let zero = Self(.B, [.z, .u, .d, .s, .e], satisfaction: nil, dissatisfaction: .op(1))
    /// `1`: `1 [+1]`. Satisfied with nothing; never dissatisfied.
    package static let one = Self(.B, [.z, .u, .f], satisfaction: .op(1), dissatisfaction: nil)
    /// `pk_k(key)`: `<key> [+1]`, with a signature (or an empty one) below it.
    package static func pkK(in context: MiniscriptContext) -> Self {
        let push = Cost.op(1)
        return Self(
            .K, [.o, .n, .d, .u, .s, .e], satisfaction: .witness(1, size: signatureSize(context)).then(push),
            dissatisfaction: .witness(1, size: emptySize).then(push))
    }
    /// `pk_h(key)`: `DUP [+1] HASH160 <h> [+1] EQUALVERIFY [-2]`, with the key on top of a signature (or an empty one).
    package static func pkH(in context: MiniscriptContext) -> Self {
        let ops = Cost.op(1).then(.op(1)).then(.op(-2))
        let key = keySize(context)
        return Self(
            .K, [.n, .d, .u, .s, .e], satisfaction: .witness(2, size: signatureSize(context) + key).then(ops),
            dissatisfaction: .witness(2, size: emptySize + key).then(ops))
    }
    /// `sha256(h)`, `hash256(h)`, `ripemd160(h)`, `hash160(h)`:
    /// `SIZE [+1] <32> [+1] EQUALVERIFY [-2] SHA256 <h> [+1] EQUAL [-1]`, with the preimage.
    ///
    /// The type system counts a 32-byte value that isn't the preimage as a dissatisfaction (`d`), but nobody can
    /// produce one that is known not to be the preimage, so, as in Bitcoin Core, resource costs leave it out.
    package static let hash = Self(.B, [.o, .n, .d, .u], satisfaction: hashCost, dissatisfaction: nil)
    private static let hashCost = Cost.witness(1, size: 1 + 32).then(.op(1)).then(.op(1)).then(.op(-2)).then(.op(1))
        .then(.op(-1))

    /// `older(n)`: `1 ≤ n < 2^31`. Bit 22 (the BIP 68 type flag) selects time-based locks.
    package static func older(_ n: Int) throws(ParseError) -> Self {
        guard timelockRange.contains(n) else { throw .invalidArgumentValue }
        let timelock: Timelocks = n & sequenceLocktimeTypeFlag == 0 ? .olderHeight : .olderTime
        return timelockLeaf(timelock)
    }

    /// `after(n)`: `1 ≤ n < 2^31`. Values from 500000000 are UNIX timestamps.
    package static func after(_ n: Int) throws(ParseError) -> Self {
        guard timelockRange.contains(n) else { throw .invalidArgumentValue }
        return timelockLeaf(n < locktimeThreshold ? .afterHeight : .afterTime)
    }

    /// `<n> [+1] CHECKSEQUENCEVERIFY` or `CHECKLOCKTIMEVERIFY`. Never dissatisfied.
    private static func timelockLeaf(_ timelock: Timelocks) -> Self {
        Self(.B, [.z, .f], satisfaction: .op(1), dissatisfaction: nil, timelocks: timelock)
    }

    /// `multi(k,key1,...,keyn)`: `1 ≤ k ≤ n ≤ 20`, P2WSH only.
    package static func multi(k: Int, keyCount n: Int, context: MiniscriptContext) throws(ParseError) -> Self {
        guard context == .p2wsh else { throw .invalidContext(fragment: "multi") }
        guard k >= 1, k <= n, n <= maxMultiKeys else { throw .invalidArgumentValue }
        // A dummy element and k signatures (or empty ones); `<k> <key1> … <keyn> <n> [+n+2] CHECKMULTISIG [-(n+k+2)]`.
        var ops = Cost(net: n + 2, peak: n + 2).then(.op(-(n + k + 2)))
        ops.multisigKeys = n
        let sat = Cost.witness(k + 1, size: emptySize + k * signatureSize(context))
        let dsat = Cost.witness(k + 1, size: (k + 1) * emptySize)
        return Self(.B, [.n, .d, .u, .s, .e], satisfaction: sat.then(ops), dissatisfaction: dsat.then(ops))
    }

    /// `multi_a(k,key1,...,keyn)`: `1 ≤ k ≤ n`, Tapscript only.
    package static func multiA(k: Int, keyCount n: Int, context: MiniscriptContext) throws(ParseError) -> Self {
        guard context == .tapscript else { throw .invalidContext(fragment: "multi_a") }
        guard k >= 1, k <= n else { throw .invalidArgumentValue }
        // n signatures (or empty ones); `<key1> [+1] CHECKSIG [-1]`, then `<keyi> [+1] CHECKSIGADD [-2]` for each other
        // key, then `<k> [+1] NUMEQUAL [-1]`.
        var ops = Cost.op(1).then(.op(-1))
        for _ in 1..<n { ops = ops.then(.op(1)).then(.op(-2)) }
        ops = ops.then(.op(1)).then(.op(-1))
        let sat = Cost.witness(n, size: k * signatureSize(context) + (n - k) * emptySize)
        let dsat = Cost.witness(n, size: n * emptySize)
        return Self(.B, [.d, .u, .s, .e], satisfaction: sat.then(ops), dissatisfaction: dsat.then(ops))
    }

    // MARK: Wrappers

    /// A single wrapper (`a`, `s`, `c`, `t`, `d`, `v`, `j`, `n`, `l` or `u`) applied to `x`.
    package static func wrapper(_ name: String, _ x: Self, context: MiniscriptContext) throws(ParseError) -> Self {
        func require(_ type: ExpressionType, _ mods: TypeModifier...) throws(ParseError) {
            guard x.type == type, mods.allSatisfy(x.has) else { throw .invalidWrapperArgumentType }
        }
        func keep(_ mods: TypeModifier...) -> Set<TypeModifier> { Set(mods.filter(x.has)) }
        func make(
            _ type: ExpressionType, _ mods: Set<TypeModifier>, _ sat: SatisfactionCost?, _ dsat: SatisfactionCost?
        ) -> Self {
            Self(
                type, mods, nonMalleable: x.isNonMalleable, satisfaction: sat, dissatisfaction: dsat,
                timelocks: x.timelocks, noTimelockMixing: x.noTimelockMixing)
        }
        // `IF [-1]` or `NOTIF [-1]` consumes the condition.
        let branch = Cost.op(-1)
        switch name {
        case "a":
            // `TOALTSTACK [X] FROMALTSTACK`: moving between stacks doesn't change the total.
            try require(.B)
            return make(.W, keep(.d, .u, .s, .f, .e), x.satisfaction, x.dissatisfaction)
        case "s":
            // `SWAP [X]`
            try require(.B, .o)
            return make(.W, keep(.d, .u, .s, .f, .e), x.satisfaction, x.dissatisfaction)
        case "c":
            // `[X] CHECKSIG [-1]`
            try require(.K)
            let checkSig = Cost.op(-1)
            return make(
                .B, keep(.o, .n, .d, .f, .e).union([.u, .s]), x.satisfaction.then(checkSig),
                x.dissatisfaction.then(checkSig))
        case "d":
            // `DUP [+1] IF [-1] [X] ENDIF`, with 1 (satisfied) or an empty element (dissatisfied).
            try require(.V, .z)
            let dupIf = Cost.op(1).then(branch)
            // `u` only in Tapscript, where `IF` requires its argument to be exactly empty or 1 (MINIMALIF).
            let mods: Set<TypeModifier> = context == .tapscript ? [.o, .n, .d, .u, .e] : [.o, .n, .d, .e]
            return make(
                .B, mods.union(keep(.s)), Cost.witness(1, size: oneSize).then(dupIf).then(x.satisfaction),
                Cost.witness(1, size: emptySize).then(dupIf))
        case "v":
            // `[X] VERIFY [-1]`, or X's last operation in its VERIFY form, which has the same effect.
            try require(.B)
            return make(.V, keep(.z, .o, .n, .s).union([.f]), x.satisfaction.then(.op(-1)), nil)
        case "j":
            // `SIZE [+1] 0NOTEQUAL IF [-1] [X] ENDIF`; dissatisfied with an empty element, which stays as the result.
            try require(.B, .n)
            let sizeIf = Cost.op(1).then(branch)
            var mods = keep(.o, .u, .s).union([.n, .d])
            if x.has(.f) { mods.insert(.e) }
            return make(.B, mods, sizeIf.then(x.satisfaction), Cost.witness(1, size: emptySize).then(sizeIf))
        case "n":
            // `[X] 0NOTEQUAL`
            try require(.B)
            return make(.B, keep(.z, .o, .n, .d, .s, .f, .e).union([.u]), x.satisfaction, x.dissatisfaction)
        // Sugar
        case "t": return try andV(x, .one)
        case "l": return try orI(.zero, x)
        case "u": return try orI(x, .zero)
        default: throw .unrecognizedWrapper(name)
        }
    }

    // MARK: Combinators

    /// `andor(X,Y,Z)`: X is `Bdu`; Y and Z are both `B`, `K` or `V`. `[X] NOTIF [Z] ELSE [Y] ENDIF`.
    package static func andOr(_ x: Self, _ y: Self, _ z: Self) throws(ParseError) -> Self {
        guard x.type == .B, x.has(.d), x.has(.u), isBKV(y.type), z.type == y.type else {
            throw .invalidFragmentArgumentType
        }
        var mods = Set<TypeModifier>()
        if x.has(.z) && y.has(.z) && z.has(.z) { mods.insert(.z) }
        if (x.has(.z) && y.has(.o) && z.has(.o)) || (x.has(.o) && y.has(.z) && z.has(.z)) { mods.insert(.o) }
        if y.has(.u) && z.has(.u) { mods.insert(.u) }
        if z.has(.d) { mods.insert(.d) }
        if z.has(.s) && (x.has(.s) || y.has(.s)) { mods.insert(.s) }
        if z.has(.f) && (x.has(.s) || y.has(.f)) { mods.insert(.f) }
        if z.has(.e) && (x.has(.s) || y.has(.f)) { mods.insert(.e) }
        let nonMalleable = all(x, y, z) && x.has(.e) && (x.has(.s) || y.has(.s) || z.has(.s))
        let notIf = Cost.op(-1)
        let sat = Cost.worst(
            x.satisfaction.then(notIf).then(y.satisfaction), x.dissatisfaction.then(notIf).then(z.satisfaction))
        let dsat = x.dissatisfaction.then(notIf).then(z.dissatisfaction)
        // Only X and Y are satisfied together.
        return combined(y.type, mods, nonMalleable, sat, dsat, [x, y, z], together: [x, y])
    }

    /// `and_n(X,Y) = andor(X,Y,0)`
    package static func andN(_ x: Self, _ y: Self) throws(ParseError) -> Self { try andOr(x, y, .zero) }

    /// `and_v(X,Y)`: X is `V`; Y is `B`, `K` or `V`. `[X] [Y]`.
    package static func andV(_ x: Self, _ y: Self) throws(ParseError) -> Self {
        guard x.type == .V, isBKV(y.type) else { throw .invalidFragmentArgumentType }
        var mods = Set<TypeModifier>()
        if x.has(.z) && y.has(.z) { mods.insert(.z) }
        if (x.has(.z) && y.has(.o)) || (x.has(.o) && y.has(.z)) { mods.insert(.o) }
        if x.has(.n) || (x.has(.z) && y.has(.n)) { mods.insert(.n) }
        if y.has(.u) { mods.insert(.u) }
        if x.has(.s) || y.has(.s) { mods.insert(.s) }
        if x.has(.s) || y.has(.f) { mods.insert(.f) }
        let sat = x.satisfaction.then(y.satisfaction)
        return combined(y.type, mods, all(x, y), sat, nil, [x, y], together: [x, y])
    }

    /// `and_b(X,Y)`: X is `B`; Y is `W`. `[X] [Y] BOOLAND`.
    package static func andB(_ x: Self, _ y: Self) throws(ParseError) -> Self {
        guard x.type == .B, y.type == .W else { throw .invalidFragmentArgumentType }
        var mods: Set<TypeModifier> = [.u]
        if x.has(.z) && y.has(.z) { mods.insert(.z) }
        if (x.has(.z) && y.has(.o)) || (x.has(.o) && y.has(.z)) { mods.insert(.o) }
        if x.has(.n) || (x.has(.z) && y.has(.n)) { mods.insert(.n) }
        if x.has(.d) && y.has(.d) { mods.insert(.d) }
        if x.has(.s) || y.has(.s) { mods.insert(.s) }
        if (x.has(.f) && y.has(.f)) || (x.has(.s) && x.has(.f)) || (y.has(.s) && y.has(.f)) { mods.insert(.f) }
        if x.has(.e) && y.has(.e) && x.has(.s) && y.has(.s) { mods.insert(.e) }
        let boolAnd = Cost.op(-1)
        let sat = x.satisfaction.then(y.satisfaction).then(boolAnd)
        let dsat = x.dissatisfaction.then(y.dissatisfaction).then(boolAnd)
        return combined(.B, mods, all(x, y), sat, dsat, [x, y], together: [x, y])
    }

    /// `or_b(X,Z)`: X is `Bd`; Z is `Wd`. `[X] [Z] BOOLOR`.
    package static func orB(_ x: Self, _ z: Self) throws(ParseError) -> Self {
        guard x.type == .B, x.has(.d), z.type == .W, z.has(.d) else { throw .invalidFragmentArgumentType }
        var mods: Set<TypeModifier> = [.d, .u]
        if x.has(.z) && z.has(.z) { mods.insert(.z) }
        if (x.has(.z) && z.has(.o)) || (x.has(.o) && z.has(.z)) { mods.insert(.o) }
        if x.has(.s) && z.has(.s) { mods.insert(.s) }
        if x.has(.e) && z.has(.e) { mods.insert(.e) }
        let nonMalleable = all(x, z) && x.has(.e) && z.has(.e) && (x.has(.s) || z.has(.s))
        let boolOr = Cost.op(-1)
        let sat = Cost.worst(
            x.satisfaction.then(z.dissatisfaction), x.dissatisfaction.then(z.satisfaction)
        ).then(boolOr)
        let dsat = x.dissatisfaction.then(z.dissatisfaction).then(boolOr)
        return combined(.B, mods, nonMalleable, sat, dsat, [x, z])
    }

    /// `or_c(X,Z)`: X is `Bdu`; Z is `V`. `[X] NOTIF [Z] ENDIF`.
    package static func orC(_ x: Self, _ z: Self) throws(ParseError) -> Self {
        guard x.type == .B, x.has(.d), x.has(.u), z.type == .V else { throw .invalidFragmentArgumentType }
        var mods: Set<TypeModifier> = [.f]
        if x.has(.z) && z.has(.z) { mods.insert(.z) }
        if x.has(.o) && z.has(.z) { mods.insert(.o) }
        if x.has(.s) && z.has(.s) { mods.insert(.s) }
        let nonMalleable = all(x, z) && x.has(.e) && (x.has(.s) || z.has(.s))
        let notIf = Cost.op(-1)
        let sat = Cost.worst(x.satisfaction.then(notIf), x.dissatisfaction.then(notIf).then(z.satisfaction))
        return combined(.V, mods, nonMalleable, sat, nil, [x, z])
    }

    /// `or_d(X,Z)`: X is `Bdu`; Z is `B`. `[X] IFDUP NOTIF [Z] ENDIF`.
    package static func orD(_ x: Self, _ z: Self) throws(ParseError) -> Self {
        guard x.type == .B, x.has(.d), x.has(.u), z.type == .B else { throw .invalidFragmentArgumentType }
        var mods = Set<TypeModifier>()
        if x.has(.z) && z.has(.z) { mods.insert(.z) }
        if x.has(.o) && z.has(.z) { mods.insert(.o) }
        if x.has(.s) && z.has(.s) { mods.insert(.s) }
        for mod in [TypeModifier.d, .u, .f, .e] where z.has(mod) { mods.insert(mod) }
        let nonMalleable = all(x, z) && x.has(.e) && (x.has(.s) || z.has(.s))
        // `IFDUP` duplicates a nonzero result [+1] and leaves a zero one [0]; `NOTIF` consumes it [-1].
        let notIf = Cost.op(-1)
        let sat = Cost.worst(
            x.satisfaction.then(.op(1)).then(notIf), x.dissatisfaction.then(notIf).then(z.satisfaction))
        let dsat = x.dissatisfaction.then(notIf).then(z.dissatisfaction)
        return combined(.B, mods, nonMalleable, sat, dsat, [x, z])
    }

    /// `or_i(X,Z)`: X and Z are both `B`, `K` or `V`. `IF [X] ELSE [Z] ENDIF`, with 1 (for X) or an empty element.
    package static func orI(_ x: Self, _ z: Self) throws(ParseError) -> Self {
        guard isBKV(x.type), z.type == x.type else { throw .invalidFragmentArgumentType }
        var mods = Set<TypeModifier>()
        if x.has(.z) && z.has(.z) { mods.insert(.o) }
        if x.has(.u) && z.has(.u) { mods.insert(.u) }
        if x.has(.d) || z.has(.d) { mods.insert(.d) }
        if x.has(.s) && z.has(.s) { mods.insert(.s) }
        if x.has(.f) && z.has(.f) { mods.insert(.f) }
        if (x.has(.e) && z.has(.f)) || (z.has(.e) && x.has(.f)) { mods.insert(.e) }
        let nonMalleable = all(x, z) && (x.has(.s) || z.has(.s))
        // 1 selects X, an empty element Z.
        let first = Cost.witness(1, size: oneSize).then(.op(-1))
        let second = Cost.witness(1, size: emptySize).then(.op(-1))
        let sat = Cost.worst(first.then(x.satisfaction), second.then(z.satisfaction))
        let dsat = Cost.worst(first.then(x.dissatisfaction), second.then(z.dissatisfaction))
        return combined(x.type, mods, nonMalleable, sat, dsat, [x, z])
    }

    /// `thresh(k,X1,...,Xn)`: `1 ≤ k ≤ n`; X1 is `Bdu`; the others are `Wdu`.
    /// `[X1] [X2] ADD … [Xn] ADD <k> EQUAL`.
    package static func thresh(k: Int, _ subs: [Self]) throws(ParseError) -> Self {
        guard k >= 1, k <= subs.count else { throw .invalidArgumentValue }
        for (i, sub) in subs.enumerated() {
            guard sub.type == (i == 0 ? .B : .W), sub.has(.d), sub.has(.u) else { throw .invalidFragmentArgumentType }
        }
        var mods: Set<TypeModifier> = [.d, .u]
        let zCount = subs.count { $0.has(.z) }
        if zCount == subs.count { mods.insert(.z) }
        if zCount == subs.count - 1 && subs.contains(where: { !$0.has(.z) && $0.has(.o) }) { mods.insert(.o) }
        let allE = subs.allSatisfy { $0.has(.e) }
        let sCount = subs.count { $0.has(.s) }
        // At most k-1 subexpressions can be satisfied without a signature, so k satisfied ones include a signature.
        if sCount >= subs.count - k + 1 { mods.insert(.s) }
        if allE && sCount == subs.count { mods.insert(.e) }
        let nonMalleable = allE && subs.allSatisfy(\.isNonMalleable) && sCount >= subs.count - k

        // costs[j]: the worst way to satisfy exactly j of the subexpressions so far, and dissatisfy the others.
        var costs: [SatisfactionCost?] = [Cost.empty]
        for (i, sub) in subs.enumerated() {
            let add = i == 0 ? Cost.empty : .op(-1)
            let sat = sub.satisfaction.then(add)
            let dsat = sub.dissatisfaction.then(add)
            var next: [SatisfactionCost?] = [costs[0].then(dsat)]
            for j in 1..<costs.count { next.append(Cost.worst(costs[j].then(dsat), costs[j - 1].then(sat))) }
            next.append(costs[costs.count - 1].then(sat))
            costs = next
        }
        let equal = Cost.op(1).then(.op(-1))
        // With k ≥ 2 several subexpressions are satisfied together.
        return combined(
            .B, mods, nonMalleable, costs[k].then(equal), costs[0].then(equal), subs, together: k >= 2 ? subs : [])
    }

    private static func isBKV(_ type: ExpressionType) -> Bool { type == .B || type == .K || type == .V }

    /// Whether all subexpressions are non-malleable.
    private static func all(_ subs: Self...) -> Bool { subs.allSatisfy(\.isNonMalleable) }

    /// Combines the timelocks of `subs`; `together` are the subexpressions a single satisfaction may need at once.
    private static func combined(
        _ type: ExpressionType, _ mods: Set<TypeModifier>, _ nonMalleable: Bool, _ sat: SatisfactionCost?,
        _ dsat: SatisfactionCost?, _ subs: [Self], together: [Self] = []
    ) -> Self {
        var noMixing = subs.allSatisfy(\.noTimelockMixing)
        for i in together.indices {
            for j in together.indices where j > i && together[i].timelocks.conflict(with: together[j].timelocks) {
                noMixing = false
            }
        }
        let timelocks = subs.reduce(into: Timelocks()) { $0.formUnion($1.timelocks) }
        return Self(
            type, mods, nonMalleable: nonMalleable, satisfaction: sat, dissatisfaction: dsat, timelocks: timelocks,
            noTimelockMixing: noMixing)
    }
}
