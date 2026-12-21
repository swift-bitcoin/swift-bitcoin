/// A parsed Miniscript expression, before type checking.
package indirect enum ASTNode: Sendable {
    case wrapper(String, ASTNode)
    case fragment(String, [ASTNode])
    case arg(String)

    package init?(_ source: String) throws(ParseError) {
        var tokens = Token.tokenize(source)
        if tokens.isEmpty {
            return nil
        }
        self = try parseRecursive(&tokens)
        guard tokens.isEmpty else {
            throw .unrecognizedSymbolsAtEnd
        }
    }

    package var desugared: Self {
        switch self {
        case .wrapper(let name, let x):
            switch name {
            case "t":
                .fragment("and_v", [x.desugared, .arg("1")])
            case "l":
                .fragment("or_i", [.arg("0"), x.desugared])
            case "u":
                .fragment("or_i", [x.desugared, .arg("0")])
            default:
                .wrapper(name, x.desugared)
            }
        case .fragment(let name, let args):
            switch name {
            // Sugar with the wrong argument count is left as is, and rejected by `properties`.
            case "pk" where args.count == 1:
                .wrapper("c", .fragment("pk_k", [args[0].desugared]))
            case "pkh" where args.count == 1:
                .wrapper("c", .fragment("pk_h", [args[0].desugared]))
            case "and_n" where args.count == 2:
                .fragment("andor", [args[0].desugared, args[1].desugared, .arg("0")])
            default:
                .fragment(name, args.map(\.desugared))
            }
        case .arg(_):
            self
        }
    }

    /// Type and properties, derived with the shared rules in ``MiniscriptProperties``. Call on a desugared tree.
    package func properties(in context: MiniscriptContext) throws(ParseError) -> MiniscriptProperties {
        switch self {
        case .wrapper(let name, let x):
            return try .wrapper(name, x.properties(in: context), context: context)
        case .fragment(let name, let args):
            func count(_ n: Int) throws(ParseError) {
                guard args.count == n else { throw .wrongArgumentCount(fragment: name) }
            }
            func sub(_ i: Int) throws(ParseError) -> MiniscriptProperties { try args[i].properties(in: context) }
            func number(_ i: Int) throws(ParseError) -> Int {
                guard case .arg(let val) = args[i], let n = Int(val) else { throw .invalidArgumentValue }
                return n
            }
            switch name {
            case "pk_k":
                try count(1)
                return .pkK
            case "pk_h":
                try count(1)
                return .pkH
            case "sha256", "ripemd160", "hash256", "hash160":
                try count(1)
                return .hash
            case "older":
                try count(1)
                return try .older(number(0))
            case "after":
                try count(1)
                return try .after(number(0))
            case "andor":
                try count(3)
                return try .andOr(sub(0), sub(1), sub(2))
            case "and_v", "and_b", "or_b", "or_c", "or_d", "or_i":
                try count(2)
                let (x, y) = (try sub(0), try sub(1))
                return switch name {
                case "and_v": try .andV(x, y)
                case "and_b": try .andB(x, y)
                case "or_b": try .orB(x, y)
                case "or_c": try .orC(x, y)
                case "or_d": try .orD(x, y)
                default: try .orI(x, y)
                }
            case "thresh":
                guard args.count >= 2 else { throw .invalidArgumentValue }
                let k = try number(0)
                let subs = try args.dropFirst().map { arg throws(ParseError) in try arg.properties(in: context) }
                return try .thresh(k: k, subs)
            case "multi", "multi_a":
                guard args.count >= 2 else { throw .invalidArgumentValue }
                let k = try number(0)
                return name == "multi"
                    ? try .multi(k: k, keyCount: args.count - 1, context: context)
                    : try .multiA(k: k, keyCount: args.count - 1, context: context)
            case "pk", "pkh", "and_n":
                // Only reached when desugaring skipped them because of a wrong argument count.
                throw .wrongArgumentCount(fragment: name)
            default:
                throw .unrecognizedFragment(name)
            }
        case .arg(let value):
            return switch value {
            case "0": .zero
            case "1": .one
            default: .constant
            }
        }
    }

}

extension ASTNode: CustomStringConvertible {
    package var description: String {
        switch self {
        case .wrapper(let name, let arg):
            if case .wrapper(_, _) = arg {
                "\(name)\(arg.description)"
            } else {
                "\(name):\(arg.description)"
            }
        case .fragment(let name, let args):
            "\(name)(\(args.map(\.description).joined(separator: ",")))"
        case .arg(let value):
            value.description
        }
    }
}

private func parseRecursive(_ tokens: inout [Token]) throws(ParseError) -> ASTNode {
    let token = tokens.removeFirst()
    switch token {
    case .argument(let value):
        return .arg(value)
    case .wrapper(let name):
        guard var next = tokens.first else {
            throw .missingWrapperArgument
        }
        if case .colon = next {
            tokens.removeFirst()
            guard let nextNext = tokens.first else {
                throw .missingWrapperArgument
            }
            next = nextNext
        }
        switch next {
        // `0` and `1` are expressions too, e.g. `v:1` or `a:0`.
        case .wrapper(_), .fragment(_), .argument("0"), .argument("1"): break
        default: throw .invalidWrapperArgument
        }
        return .wrapper(name, try parseRecursive(&tokens))
    case .fragment(let name):
        guard let next = tokens.first, case .parenOpen = next else {
            throw .missingFragmentArguments
        }
        tokens.removeFirst()
        guard let nextNext = tokens.first else {
            throw .missingFragmentArguments
        }
        switch nextNext {
        case .argument(_), .wrapper(_), .fragment(_): break
        default: throw .invalidFragmentArgument
        }
        var more = true
        var args = [ASTNode]()
        while more {
            args.append(try parseRecursive(&tokens))
            guard let next = tokens.first else {
                throw .invalidFragmentArguments
            }
            switch next {
            case .parenClose:
                tokens.removeFirst()
                more = false
            case .comma:
                tokens.removeFirst()
                // If we got a comma, next must be a legit arg
                guard let nextNext = tokens.first else {
                    throw .missingFragmentArguments
                }
                switch nextNext {
                case .argument(_), .wrapper(_), .fragment(_): break
                default: throw .invalidFragmentArgument
                }
            default:
                // Not ",", not ")"
                throw .invalidFragmentArguments
            }
        }
        return .fragment(name, args)
    default:
        throw .unrecognizedSymbol
    }
}
