public import struct BitcoinBase.Script

public struct Miniscript {
    public init(_ source: String) throws(ParseError) {
        guard let root = try ASTNode(source) else {
            throw .emptyExpression
        }
        let desugared = root.desugared
        properties = try desugared.properties
        evaluated = try desugared.evaluated
    }

    public let properties: MiniscriptProperties
    public let evaluated: [Script.Operation]
}
