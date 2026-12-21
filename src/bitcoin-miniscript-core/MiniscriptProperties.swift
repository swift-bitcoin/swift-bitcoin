/// The type and properties of a Miniscript expression, as defined by the Miniscript type system.
///
/// The rules live here and only here: both ``Miniscript`` (parsing) and the DSL (``MiniscriptExp/properties``) derive
/// properties through the static functions below.
public struct MiniscriptProperties: Equatable, Sendable {
    package init(_ type: ExpressionType, _ mods: Set<TypeModifier>, timelocks: Timelocks = [], noTimelockMixing: Bool = true) {
        self.type = type
        self.mods = mods
        self.timelocks = timelocks
        self.noTimelockMixing = noTimelockMixing
    }

    public let type: ExpressionType
    public let mods: Set<TypeModifier>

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

extension MiniscriptProperties {
    /// Valid values of `n` in `older(n)` and `after(n)`: `1 ≤ n < 2^31`.
    public static let timelockRange = 1..<0x8000_0000
    /// Maximum number of keys in `multi` (`CHECKMULTISIG` limit).
    public static let maxMultiKeys = 20
    /// BIP 68: set in `older(n)` for time-based relative locks.
    package static let sequenceLocktimeTypeFlag = 1 << 22
    /// `after(n)` values from this one on are UNIX timestamps (`LOCKTIME_THRESHOLD`).
    package static let locktimeThreshold = 500_000_000

    /// A non-expression argument such as a key, hash or number.
    package static let constant = Self(.constant, [])

    // MARK: Leaves

    /// `0`
    package static let zero = Self(.B, [.z, .u, .d])
    /// `1`
    package static let one = Self(.B, [.z, .u])
    /// `pk_k(key)`
    package static let pkK = Self(.K, [.o, .n, .d, .u])
    /// `pk_h(key)`
    package static let pkH = Self(.K, [.n, .d, .u])
    /// `sha256(h)`, `hash256(h)`, `ripemd160(h)`, `hash160(h)`
    package static let hash = Self(.B, [.o, .n, .d, .u])

    /// `older(n)`: `1 ≤ n < 2^31`. Bit 22 (the BIP 68 type flag) selects time-based locks.
    package static func older(_ n: Int) throws(ParseError) -> Self {
        guard timelockRange.contains(n) else { throw .invalidArgumentValue }
        return Self(.B, [.z], timelocks: n & sequenceLocktimeTypeFlag == 0 ? .olderHeight : .olderTime)
    }

    /// `after(n)`: `1 ≤ n < 2^31`. Values from 500000000 are UNIX timestamps.
    package static func after(_ n: Int) throws(ParseError) -> Self {
        guard timelockRange.contains(n) else { throw .invalidArgumentValue }
        return Self(.B, [.z], timelocks: n < locktimeThreshold ? .afterHeight : .afterTime)
    }

    /// `multi(k,key1,...,keyn)`: `1 ≤ k ≤ n ≤ 20`, P2WSH only.
    package static func multi(k: Int, keyCount n: Int, context: MiniscriptContext) throws(ParseError) -> Self {
        guard context == .p2wsh else { throw .invalidContext(fragment: "multi") }
        guard k >= 1, k <= n, n <= maxMultiKeys else { throw .invalidArgumentValue }
        return Self(.B, [.n, .d, .u])
    }

    /// `multi_a(k,key1,...,keyn)`: `1 ≤ k ≤ n`, Tapscript only.
    package static func multiA(k: Int, keyCount n: Int, context: MiniscriptContext) throws(ParseError) -> Self {
        guard context == .tapscript else { throw .invalidContext(fragment: "multi_a") }
        guard k >= 1, k <= n else { throw .invalidArgumentValue }
        return Self(.B, [.d, .u])
    }

    // MARK: Wrappers

    /// A single wrapper (`a`, `s`, `c`, `t`, `d`, `v`, `j`, `n`, `l` or `u`) applied to `x`.
    package static func wrapper(_ name: String, _ x: Self, context: MiniscriptContext) throws(ParseError) -> Self {
        func require(_ type: ExpressionType, _ mods: TypeModifier...) throws(ParseError) {
            guard x.type == type, mods.allSatisfy(x.has) else { throw .invalidWrapperArgumentType }
        }
        func keep(_ mods: TypeModifier...) -> Set<TypeModifier> { Set(mods.filter(x.has)) }
        let result: (ExpressionType, Set<TypeModifier>)
        switch name {
        case "a":
            try require(.B)
            result = (.W, keep(.d, .u))
        case "s":
            try require(.B, .o)
            result = (.W, keep(.d, .u))
        case "c":
            try require(.K)
            result = (.B, keep(.o, .n, .d).union([.u]))
        case "d":
            try require(.V, .z)
            // `u` only in Tapscript, where `IF` requires its argument to be exactly empty or 1 (MINIMALIF).
            result = (.B, context == .tapscript ? [.o, .n, .d, .u] : [.o, .n, .d])
        case "v":
            try require(.B)
            result = (.V, keep(.z, .o, .n))
        case "j":
            try require(.B, .n)
            result = (.B, keep(.o, .u).union([.n, .d]))
        case "n":
            try require(.B)
            result = (.B, keep(.z, .o, .n, .d).union([.u]))
        // Sugar
        case "t": return try andV(x, .one)
        case "l": return try orI(.zero, x)
        case "u": return try orI(x, .zero)
        default: throw .unrecognizedWrapper(name)
        }
        return Self(result.0, result.1, timelocks: x.timelocks, noTimelockMixing: x.noTimelockMixing)
    }

    // MARK: Combinators

    /// `andor(X,Y,Z)`: X is `Bdu`; Y and Z are both `B`, `K` or `V`.
    package static func andOr(_ x: Self, _ y: Self, _ z: Self) throws(ParseError) -> Self {
        guard x.type == .B, x.has(.d), x.has(.u), isBKV(y.type), z.type == y.type else {
            throw .invalidFragmentArgumentType
        }
        var mods = Set<TypeModifier>()
        if x.has(.z) && y.has(.z) && z.has(.z) { mods.insert(.z) }
        if (x.has(.z) && y.has(.o) && z.has(.o)) || (x.has(.o) && y.has(.z) && z.has(.z)) { mods.insert(.o) }
        if y.has(.u) && z.has(.u) { mods.insert(.u) }
        if z.has(.d) { mods.insert(.d) }
        // Only X and Y are satisfied together.
        return combined(y.type, mods, [x, y, z], together: [x, y])
    }

    /// `and_n(X,Y) = andor(X,Y,0)`
    package static func andN(_ x: Self, _ y: Self) throws(ParseError) -> Self { try andOr(x, y, .zero) }

    /// `and_v(X,Y)`: X is `V`; Y is `B`, `K` or `V`.
    package static func andV(_ x: Self, _ y: Self) throws(ParseError) -> Self {
        guard x.type == .V, isBKV(y.type) else { throw .invalidFragmentArgumentType }
        var mods = Set<TypeModifier>()
        if x.has(.z) && y.has(.z) { mods.insert(.z) }
        if (x.has(.z) && y.has(.o)) || (x.has(.o) && y.has(.z)) { mods.insert(.o) }
        if x.has(.n) || (x.has(.z) && y.has(.n)) { mods.insert(.n) }
        if y.has(.u) { mods.insert(.u) }
        return combined(y.type, mods, [x, y], together: [x, y])
    }

    /// `and_b(X,Y)`: X is `B`; Y is `W`.
    package static func andB(_ x: Self, _ y: Self) throws(ParseError) -> Self {
        guard x.type == .B, y.type == .W else { throw .invalidFragmentArgumentType }
        var mods: Set<TypeModifier> = [.u]
        if x.has(.z) && y.has(.z) { mods.insert(.z) }
        if (x.has(.z) && y.has(.o)) || (x.has(.o) && y.has(.z)) { mods.insert(.o) }
        if x.has(.n) || (x.has(.z) && y.has(.n)) { mods.insert(.n) }
        if x.has(.d) && y.has(.d) { mods.insert(.d) }
        return combined(.B, mods, [x, y], together: [x, y])
    }

    /// `or_b(X,Z)`: X is `Bd`; Z is `Wd`.
    package static func orB(_ x: Self, _ z: Self) throws(ParseError) -> Self {
        guard x.type == .B, x.has(.d), z.type == .W, z.has(.d) else { throw .invalidFragmentArgumentType }
        var mods: Set<TypeModifier> = [.d, .u]
        if x.has(.z) && z.has(.z) { mods.insert(.z) }
        if (x.has(.z) && z.has(.o)) || (x.has(.o) && z.has(.z)) { mods.insert(.o) }
        return combined(.B, mods, [x, z])
    }

    /// `or_c(X,Z)`: X is `Bdu`; Z is `V`.
    package static func orC(_ x: Self, _ z: Self) throws(ParseError) -> Self {
        guard x.type == .B, x.has(.d), x.has(.u), z.type == .V else { throw .invalidFragmentArgumentType }
        var mods = Set<TypeModifier>()
        if x.has(.z) && z.has(.z) { mods.insert(.z) }
        if x.has(.o) && z.has(.z) { mods.insert(.o) }
        return combined(.V, mods, [x, z])
    }

    /// `or_d(X,Z)`: X is `Bdu`; Z is `B`.
    package static func orD(_ x: Self, _ z: Self) throws(ParseError) -> Self {
        guard x.type == .B, x.has(.d), x.has(.u), z.type == .B else { throw .invalidFragmentArgumentType }
        var mods = Set<TypeModifier>()
        if x.has(.z) && z.has(.z) { mods.insert(.z) }
        if x.has(.o) && z.has(.z) { mods.insert(.o) }
        if z.has(.d) { mods.insert(.d) }
        if z.has(.u) { mods.insert(.u) }
        return combined(.B, mods, [x, z])
    }

    /// `or_i(X,Z)`: X and Z are both `B`, `K` or `V`.
    package static func orI(_ x: Self, _ z: Self) throws(ParseError) -> Self {
        guard isBKV(x.type), z.type == x.type else { throw .invalidFragmentArgumentType }
        var mods = Set<TypeModifier>()
        if x.has(.z) && z.has(.z) { mods.insert(.o) }
        if x.has(.u) && z.has(.u) { mods.insert(.u) }
        if x.has(.d) || z.has(.d) { mods.insert(.d) }
        return combined(x.type, mods, [x, z])
    }

    /// `thresh(k,X1,...,Xn)`: `1 ≤ k ≤ n`; X1 is `Bdu`; the others are `Wdu`.
    package static func thresh(k: Int, _ subs: [Self]) throws(ParseError) -> Self {
        guard k >= 1, k <= subs.count else { throw .invalidArgumentValue }
        for (i, sub) in subs.enumerated() {
            guard sub.type == (i == 0 ? .B : .W), sub.has(.d), sub.has(.u) else { throw .invalidFragmentArgumentType }
        }
        var mods: Set<TypeModifier> = [.d, .u]
        let zCount = subs.count { $0.has(.z) }
        if zCount == subs.count { mods.insert(.z) }
        if zCount == subs.count - 1 && subs.contains(where: { !$0.has(.z) && $0.has(.o) }) { mods.insert(.o) }
        // With k ≥ 2 several subexpressions are satisfied together.
        return combined(.B, mods, subs, together: k >= 2 ? subs : [])
    }

    private static func isBKV(_ type: ExpressionType) -> Bool { type == .B || type == .K || type == .V }

    /// Combines the timelocks of `subs`; `together` are the subexpressions a single satisfaction may need at once.
    private static func combined(
        _ type: ExpressionType, _ mods: Set<TypeModifier>, _ subs: [Self], together: [Self] = []
    ) -> Self {
        var noMixing = subs.allSatisfy(\.noTimelockMixing)
        for i in together.indices {
            for j in together.indices where j > i && together[i].timelocks.conflict(with: together[j].timelocks) {
                noMixing = false
            }
        }
        let timelocks = subs.reduce(into: Timelocks()) { $0.formUnion($1.timelocks) }
        return Self(type, mods, timelocks: timelocks, noTimelockMixing: noMixing)
    }
}
