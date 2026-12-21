import struct BitcoinBase.Script
import BitcoinCrypto
import BitcoinMiniscriptCore

extension ExpB {
    /// Reasons this expression isn't safe or practical to use as a spending policy; empty when it is sane. See
    /// ``SanityIssue``.
    public var sanityIssues: [SanityIssue] {
        // The description is the expression's Miniscript, which lists its keys.
        var keys = [String]()
        if let ast = (try? ASTNode(description)) ?? nil {
            let desugared = ast.desugared
            keys = desugared.keys
            (consume ast).tearDown()
            (consume desugared).tearDown()
        }
        return .init(properties, compiled, keys: keys, context: context)
    }

    /// Whether the expression is non-malleable, requires a signature, mixes no timelocks, has no duplicate keys and
    /// fits the resource limits of its script context.
    public var isSane: Bool { sanityIssues.isEmpty }
}

extension [SanityIssue] {
    init(_ properties: MiniscriptProperties, _ ops: [Script.Operation], keys: [String], context: Miniscript.Context) {
        self = properties.sanityIssues(context: context, resources: .init(properties, ops), keys: keys)
    }
}

extension ResourceUsage {
    init(_ properties: MiniscriptProperties, _ ops: [Script.Operation]) {
        self.init(properties, scriptSize: Script(ops).binarySize, nonPushOperations: ops.count { !$0.isPush })
    }
}

extension ExpB {
    /// Worst-case resources spending the expression uses.
    public var resources: ResourceUsage { .init(properties, compiled) }
}

extension ExpB {
    /// The smallest non-malleable witness that satisfies the expression with what `satisfier` provides. See
    /// ``Miniscript/satisfaction(using:allowMalleable:)``.
    public func satisfaction(
        using satisfier: some MiniscriptSatisfier, allowMalleable: Bool = false
    ) throws(SatisfactionError) -> Satisfaction {
        // The description is the expression's Miniscript.
        guard let miniscript = try? Miniscript(description, context: context) else {
            preconditionFailure("The DSL built an expression the parser rejects: \(description)")
        }
        return try miniscript.satisfaction(using: satisfier, allowMalleable: allowMalleable)
    }
}
