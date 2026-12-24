import BitcoinMiniscriptCore

public import struct BitcoinBase.Script

/// A type-checked Miniscript expression, parsed from text or decoded from a script.
public struct Miniscript: Equatable, Sendable, CustomStringConvertible {
    /// Expressions are equal when they compile to the same script in the same context: Miniscript's encoding is
    /// unambiguous, so they are the same expression.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.context == rhs.context && lhs.compiled == rhs.compiled
    }

    /// Parses and type-checks a Miniscript string.
    /// - Parameters:
    ///   - source: The Miniscript, such as `and_v(v:pk(K),older(144))`. Keys are compressed (33-byte) in P2WSH and
    ///     x-only (32-byte) in Tapscript.
    ///   - context: The script context the Miniscript is used in.
    ///   - allowRawKeyHashes: Accept `expr_raw_pkh(H)`, a key known only by its 20-byte hash, as rust-miniscript
    ///     does where it allows it. It isn't part of the Miniscript specification. Such an expression can't be
    ///     lifted, and satisfying it needs a satisfier that finds the key by its hash.
    public init(_ source: String, context: Context = .p2wsh, allowRawKeyHashes: Bool = false) throws(ParseError) {
        guard let root = try ASTNode(source) else {
            throw .emptyExpression
        }
        // Deep trees must not be released recursively; see `ASTNode.tearDown()`.
        let desugared = root.desugared
        (consume root).tearDown()
        if !allowRawKeyHashes && desugared.containsRawKeyHash {
            (consume desugared).tearDown()
            throw .rawKeyHashNotAllowed
        }
        try self.init(desugared: desugared, context: context)
    }

    /// Type-checks and compiles a desugared expression, which it takes ownership of.
    package init(desugared: consuming ASTNode, context: Context) throws(ParseError) {
        let tree = SyntaxTree(desugared)
        self.context = context
        properties = try tree.root.properties(in: context)
        guard properties.type == .B else {
            throw .invalidTopLevelType
        }
        compiled = try tree.root.compiled(in: context)
        keys = tree.root.keys
        self.tree = tree
    }

    /// The script context the expression is used in.
    public let context: Context
    /// The expression's type and properties, including `k`: no timelock mixing.
    public let properties: MiniscriptProperties
    /// The expression's script, as operations. `Script(miniscript)` makes a script from it.
    public let compiled: [Script.Operation]
    let keys: [String]
    /// The desugared expression.
    let tree: SyntaxTree

    /// The expression in its canonical form, with the usual abbreviations: `pk(K)` for `c:pk_k(K)`, `t:X` for
    /// `and_v(X,1)` and so on.
    public var description: String {
        let sugared = tree.root.resugared
        let text = sugared.description
        // Not in a `defer`: a `consume` there leaves the local to be released recursively.
        (consume sugared).tearDown()
        return text
    }

    /// Reasons this expression isn't safe or practical to use as a spending policy; empty when it is sane. See
    /// ``SanityIssue``.
    public var sanityIssues: [SanityIssue] { .init(properties, compiled, keys: keys, context: context) }

    /// Whether the expression is non-malleable, requires a signature, mixes no timelocks, has no duplicate keys and
    /// fits the resource limits of its script context.
    public var isSane: Bool { sanityIssues.isEmpty }

    /// The smallest non-malleable witness that satisfies the expression with what `satisfier` provides.
    ///
    /// - Parameters:
    ///   - satisfier: The signatures, preimages and timelocks available to satisfy the expression.
    ///   - allowMalleable: Also return a satisfaction that a third party could change, or that needs no signature,
    ///     when there is no other.
    /// - Throws: ``SatisfactionError``.
    public func satisfaction(
        using satisfier: some MiniscriptSatisfier, allowMalleable: Bool = false
    ) throws(SatisfactionError) -> Satisfaction {
        try tree.root.satisfaction(with: satisfier, in: context, allowMalleable: allowMalleable)
    }
}

/// Owns a syntax tree and releases it without recursion, which would overflow the stack for very deep trees.
final class SyntaxTree: @unchecked Sendable {
    // Only mutated by `deinit`.
    private(set) var root: ASTNode

    init(_ root: consuming ASTNode) {
        self.root = root
    }

    deinit {
        let root = self.root
        self.root = .arg("")
        (consume root).tearDown()
    }
}
