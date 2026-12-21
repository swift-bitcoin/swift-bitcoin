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
        let desugared = root.desugared
        self.context = context
        properties = try desugared.properties(in: context)
        guard properties.type == .B else {
            throw .invalidTopLevelType
        }
        evaluated = try desugared.evaluated(in: context)
    }

    public let context: Context
    public let properties: MiniscriptProperties
    public let evaluated: [Script.Operation]
}
