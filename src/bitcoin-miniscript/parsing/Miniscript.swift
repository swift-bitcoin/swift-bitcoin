public import struct BitcoinBase.Script

public struct Miniscript {
    /// Parses and type-checks a Miniscript string.
    /// - Parameters:
    ///   - source: The Miniscript, such as `and_v(v:pk(K),older(144))`. Keys are compressed (33-byte) in P2WSH and
    ///     x-only (32-byte) in Tapscript.
    ///   - context: The script context the Miniscript is used in.
    public init(_ source: String, context: Context = .p2wsh) throws(ParseError) {
        guard let root = try ASTNode(source) else {
            throw .emptyExpression
        }
        // Deep trees must not be released recursively; see `ASTNode.tearDown()`.
        let desugared = root.desugared
        (consume root).tearDown()
        do throws(ParseError) {
            self.context = context
            properties = try desugared.properties(in: context)
            guard properties.type == .B else {
                throw ParseError.invalidTopLevelType
            }
            evaluated = try desugared.evaluated(in: context)
            keys = desugared.keys
        } catch {
            (consume desugared).tearDown()
            throw error
        }
        (consume desugared).tearDown()
    }

    public let context: Context
    public let properties: MiniscriptProperties
    public let evaluated: [Script.Operation]
    let keys: [String]

    /// Reasons this expression isn't safe or practical to use as a spending policy; empty when it is sane. See
    /// ``SanityIssue``.
    public var sanityIssues: [SanityIssue] { .init(properties, evaluated, keys: keys, context: context) }

    /// Whether the expression is non-malleable, requires a signature, mixes no timelocks, has no duplicate keys and
    /// fits the resource limits of its script context.
    public var isSane: Bool { sanityIssues.isEmpty }
}
