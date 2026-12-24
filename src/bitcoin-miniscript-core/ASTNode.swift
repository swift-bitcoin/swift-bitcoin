/// A parsed Miniscript expression, before type checking.
///
/// Expressions can nest thousands of levels deep (a Tapscript of a few hundred kilobytes can), so nothing here
/// recurses over the tree: parsing, ``fold(_:)`` and ``tearDown()`` use explicit stacks, and their stack use doesn't
/// grow with the depth of the expression.
package indirect enum ASTNode: Sendable {
    case wrapper(String, ASTNode)
    case fragment(String, [ASTNode])
    case arg(String)

    package init?(_ source: String) throws(ParseError) {
        let tokens = Token.tokenize(source)
        if tokens.isEmpty {
            return nil
        }
        self = try Self.parse(tokens)
    }

    package var children: [ASTNode] {
        switch self {
        case .wrapper(_, let x): [x]
        case .fragment(_, let args): args
        case .arg: []
        }
    }

    /// Combines the results of every node's children into the node's result, from the leaves up.
    package func fold<R>(_ combine: (ASTNode, [R]) throws(ParseError) -> R) throws(ParseError) -> R {
        // Nodes to visit; `expanded` once their children have been pushed.
        var pending: [(node: ASTNode, expanded: Bool)] = [(self, false)]
        var results = [R]()
        while let (node, expanded) = pending.popLast() {
            let children = node.children
            if !expanded && !children.isEmpty {
                pending.append((node, true))
                for child in children.reversed() { pending.append((child, false)) }
            } else {
                let start = results.count - children.count
                let childResults = Array(results[start...])
                results.removeSubrange(start...)
                results.append(try combine(node, childResults))
            }
        }
        return results[0]
    }

    /// Releases the tree one node at a time.
    ///
    /// Swift releases an indirect enum recursively, which overflows the stack for very deep trees. Call this on a
    /// tree you own and are done with, handing it over with `consume` (`(consume tree).tearDown()`): a copy left
    /// behind would release the tree recursively later. Each node's children are held here before the node itself is
    /// released.
    package consuming func tearDown() {
        var pending = [consume self]
        while let node = pending.popLast() {
            switch node {
            case .wrapper(_, let x): pending.append(x)
            case .fragment(_, let args): pending.append(contentsOf: args)
            case .arg: break
            }
        }
    }

    /// Every key argument, as written, of a desugared expression.
    package var keys: [String] {
        var keys = [String]()
        var pending = [self]
        while let node = pending.popLast() {
            switch node {
            case .wrapper(_, let x): pending.append(x)
            case .fragment("pk_k", let args), .fragment("pk_h", let args): keys += args.compactMap(\.argument)
            case .fragment("multi", let args), .fragment("multi_a", let args):
                keys += args.dropFirst().compactMap(\.argument)
            case .fragment(_, let args): pending.append(contentsOf: args.reversed())
            case .arg: break
            }
        }
        return keys
    }

    /// The expression with every key argument replaced by `transform`'s result, sugared or not.
    package func mappingKeys(_ transform: (String) -> String) -> ASTNode {
        func key(_ node: ASTNode) -> ASTNode {
            if case .arg(let value) = node { .arg(transform(value)) } else { node }
        }
        // The combine closure doesn't throw.
        return try! fold { (node, children: [ASTNode]) in
            switch node {
            case .wrapper(let name, _): .wrapper(name, children[0])
            case .fragment(let name, _):
                switch name {
                case "pk_k", "pk_h", "pk", "pkh": .fragment(name, children.map(key))
                case "multi", "multi_a": .fragment(name, Array(children.prefix(1)) + children.dropFirst().map(key))
                default: .fragment(name, children)
                }
            case .arg: node
            }
        }
    }

    /// Whether a desugared expression has an `expr_raw_pk_h`: a key known only by its hash, which isn't part of the
    /// Miniscript specification (rust-miniscript's extension).
    package var containsRawKeyHash: Bool {
        var pending = [self]
        while let node = pending.popLast() {
            switch node {
            case .fragment("expr_raw_pk_h", _): return true
            case .wrapper(_, let x): pending.append(x)
            case .fragment(_, let args): pending.append(contentsOf: args)
            case .arg: break
            }
        }
        return false
    }

    private var argument: String? {
        if case .arg(let value) = self { value } else { nil }
    }

    package var desugared: Self {
        // The combine closure doesn't throw.
        try! fold { (node, children: [ASTNode]) in
            switch node {
            case .wrapper(let name, _):
                switch name {
                case "t": .fragment("and_v", [children[0], .arg("1")])
                case "l": .fragment("or_i", [.arg("0"), children[0]])
                case "u": .fragment("or_i", [children[0], .arg("0")])
                default: .wrapper(name, children[0])
                }
            case .fragment(let name, _):
                switch name {
                // Sugar with the wrong argument count is left as is, and rejected by `properties`.
                case "pk" where children.count == 1: .wrapper("c", .fragment("pk_k", children))
                case "pkh" where children.count == 1: .wrapper("c", .fragment("pk_h", children))
                case "expr_raw_pkh" where children.count == 1: .wrapper("c", .fragment("expr_raw_pk_h", children))
                case "and_n" where children.count == 2: .fragment("andor", children + [.arg("0")])
                default: .fragment(name, children)
                }
            case .arg: node
            }
        }
    }

    /// The inverse of ``desugared``: the canonical way to write the expression, with the abbreviations of the
    /// specification (`pk`, `pkh`, `and_n`, `t:`, `l:` and `u:`).
    package var resugared: Self {
        func isArg(_ node: ASTNode, _ value: String) -> Bool {
            if case .arg(value) = node { true } else { false }
        }
        // The combine closure doesn't throw.
        return try! fold { (node, children: [ASTNode]) in
            switch node {
            case .wrapper("c", .fragment("pk_k", _)): return .fragment("pk", children[0].children)
            case .wrapper("c", .fragment("pk_h", _)): return .fragment("pkh", children[0].children)
            case .wrapper("c", .fragment("expr_raw_pk_h", _)): return .fragment("expr_raw_pkh", children[0].children)
            case .wrapper(let name, _): return .wrapper(name, children[0])
            case .fragment(let name, let args):
                if name == "and_v", args.count == 2, isArg(args[1], "1") { return .wrapper("t", children[0]) }
                if name == "or_i", args.count == 2, isArg(args[0], "0") { return .wrapper("l", children[1]) }
                if name == "or_i", args.count == 2, isArg(args[1], "0") { return .wrapper("u", children[0]) }
                if name == "andor", args.count == 3, isArg(args[2], "0") {
                    return .fragment("and_n", Array(children.prefix(2)))
                }
                return .fragment(name, children)
            case .arg: return node
            }
        }
    }

    /// Type and properties, derived with the shared rules in ``MiniscriptProperties``. Call on a desugared tree.
    package func properties(in context: MiniscriptContext) throws(ParseError) -> MiniscriptProperties {
        try fold { (node, children: [MiniscriptProperties]) throws(ParseError) in
            try Self.nodeProperties(node, children, context: context)
        }
    }

    /// A subexpression of an analyzed expression.
    package struct Analyzed: Sendable {
        /// How many levels below the top-level expression it is.
        package let depth: Int
        /// The fragment with its non-expression arguments (`pk_k(K)`, `thresh(2)`, `and_v`), or the wrapper (`v:`).
        package let label: String
        package fileprivate(set) var properties: MiniscriptProperties
    }

    /// The properties of every subexpression of a desugared tree, top-level expression first, each followed by its
    /// subexpressions. Arguments that aren't expressions (keys, hashes, numbers) are part of their fragment's label.
    package func analyzed(in context: MiniscriptContext) throws(ParseError) -> [Analyzed] {
        var nodes = [Analyzed]()
        // Nodes to visit, whether each is a subexpression, and its `index` into `nodes` once its children have been
        // pushed.
        var pending: [(node: ASTNode, depth: Int, isExpression: Bool, index: Int?)] = [(self, 0, true, nil)]
        var results = [MiniscriptProperties]()
        while let (node, depth, isExpression, index) = pending.popLast() {
            let children = node.children
            if index == nil, isExpression {
                nodes.append(Analyzed(depth: depth, label: node.label, properties: .constant))
                pending.append((node, depth, true, nodes.count - 1))
                let expressions = node.expressionArguments
                for (i, child) in children.enumerated().reversed() {
                    pending.append((child, depth + 1, expressions.contains(i), nil))
                }
            } else {
                let start = results.count - (index == nil ? 0 : children.count)
                let properties = try Self.nodeProperties(node, Array(results[start...]), context: context)
                results.removeSubrange(start...)
                results.append(properties)
                if let index { nodes[index].properties = properties }
            }
        }
        return nodes
    }

    /// The positions of the children that are subexpressions rather than keys, hashes or numbers.
    private var expressionArguments: Range<Int> {
        switch self {
        case .wrapper: 0..<1
        case .arg: 0..<0
        case .fragment(let name, let args):
            switch name {
            case "pk_k", "pk_h", "expr_raw_pk_h", "sha256", "hash256", "ripemd160", "hash160", "older", "after",
                "multi",
                "multi_a":
                0..<0
            case "thresh": 1..<args.count
            default: 0..<args.count
            }
        }
    }

    private var label: String {
        switch self {
        case .wrapper(let name, _): return "\(name):"
        case .arg(let value): return value
        case .fragment(let name, let args):
            let expressions = expressionArguments
            let constants = args.indices.filter { !expressions.contains($0) }.compactMap { args[$0].argument }
            return constants.isEmpty ? name : "\(name)(\(constants.joined(separator: ",")))"
        }
    }

    /// The properties of `node`, given those of its children (arguments included), by the type rules.
    package static func nodeProperties(
        _ node: ASTNode, _ children: [MiniscriptProperties], context: MiniscriptContext
    ) throws(ParseError) -> MiniscriptProperties {
        switch node {
        case .wrapper(let name, _): try .wrapper(name, children[0], context: context)
        case .fragment(let name, let args): try Self.fragmentProperties(name, args, children, context: context)
        case .arg(let value):
            switch value {
            case "0": .zero
            case "1": .one
            default: .constant
            }
        }
    }

    /// The properties of fragment `name`, given its arguments and their properties.
    private static func fragmentProperties(
        _ name: String, _ args: [ASTNode], _ subs: [MiniscriptProperties], context: MiniscriptContext
    ) throws(ParseError) -> MiniscriptProperties {
        func count(_ n: Int) throws(ParseError) {
            guard args.count == n else { throw .wrongArgumentCount(fragment: name) }
        }
        func number(_ i: Int) throws(ParseError) -> Int {
            guard case .arg(let val) = args[i], let n = Int(val) else { throw .invalidArgumentValue }
            return n
        }
        switch name {
        case "pk_k":
            try count(1)
            return .pkK(in: context)
        case "pk_h", "expr_raw_pk_h":
            try count(1)
            return .pkH(in: context)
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
            return try .andOr(subs[0], subs[1], subs[2])
        case "and_v", "and_b", "or_b", "or_c", "or_d", "or_i":
            try count(2)
            let (x, y) = (subs[0], subs[1])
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
            return try .thresh(k: number(0), Array(subs.dropFirst()))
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
    }

    // MARK: Parsing

    /// An expression being parsed: wrappers waiting for their argument, and fragments collecting theirs.
    private enum Pending {
        case wrapper(String)
        case fragment(String, [ASTNode])
    }

    private static func parse(_ tokens: [Token]) throws(ParseError) -> ASTNode {
        var pending = [Pending]()
        do {
            return try parse(tokens, &pending)
        } catch {
            // Release partly built subexpressions without recursing, moving each out of `pending` first.
            while let frame = pending.popLast() {
                guard case .fragment(_, var args) = consume frame else { continue }
                while let arg = args.popLast() { (consume arg).tearDown() }
            }
            throw error
        }
    }

    private static func parse(_ tokens: [Token], _ pending: inout [Pending]) throws(ParseError) -> ASTNode {
        var i = tokens.startIndex
        func peek() -> Token? { i < tokens.endIndex ? tokens[i] : nil }
        /// After `(` or `,`: the next token must start an argument.
        func expectArgument() throws(ParseError) {
            guard let next = peek() else { throw .missingFragmentArguments }
            switch next {
            case .argument(_), .wrapper(_), .fragment(_): break
            default: throw .invalidFragmentArgument
            }
        }

        while true {
            // Read the start of an expression: wrappers and fragment names until an argument completes a node.
            guard let token = peek() else { throw .missingFragmentArguments }
            i += 1
            var node: ASTNode
            switch token {
            case .argument(let value):
                node = .arg(value)
            case .wrapper(let name):
                guard var next = peek() else { throw .missingWrapperArgument }
                if case .colon = next {
                    i += 1
                    guard let nextNext = peek() else { throw .missingWrapperArgument }
                    next = nextNext
                }
                switch next {
                // `0` and `1` are expressions too, e.g. `v:1` or `a:0`.
                case .wrapper(_), .fragment(_), .argument("0"), .argument("1"): break
                default: throw .invalidWrapperArgument
                }
                pending.append(.wrapper(name))
                continue
            case .fragment(let name):
                guard case .parenOpen = peek() else { throw .missingFragmentArguments }
                i += 1
                try expectArgument()
                pending.append(.fragment(name, []))
                continue
            default:
                throw .unrecognizedSymbol
            }

            // Complete the enclosing expressions that `node` finishes.
            completing: while let top = pending.popLast() {
                switch top {
                case .wrapper(let name):
                    node = .wrapper(name, node)
                case .fragment(let name, var args):
                    args.append(node)
                    guard let next = peek() else {
                        pending.append(.fragment(name, args))
                        throw .invalidFragmentArguments
                    }
                    switch next {
                    case .parenClose:
                        i += 1
                        node = .fragment(name, args)
                    case .comma:
                        i += 1
                        pending.append(.fragment(name, args))
                        try expectArgument()
                        break completing
                    default:
                        // Not ",", not ")"
                        pending.append(.fragment(name, args))
                        throw .invalidFragmentArguments
                    }
                }
            }
            if pending.isEmpty {
                guard i == tokens.endIndex else {
                    (consume node).tearDown()
                    throw .unrecognizedSymbolsAtEnd
                }
                return node
            }
        }
    }
}

extension ASTNode: CustomStringConvertible {
    package var description: String {
        try! fold { (node, children: [String]) in
            switch node {
            case .wrapper(let name, let arg):
                if case .wrapper(_, _) = arg { "\(name)\(children[0])" } else { "\(name):\(children[0])" }
            case .fragment(let name, _):
                "\(name)(\(children.joined(separator: ",")))"
            case .arg(let value):
                value
            }
        }
    }
}
