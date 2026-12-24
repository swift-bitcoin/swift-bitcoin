import BitcoinMiniscriptCore
import SwiftCompilerPlugin
import SwiftDiagnostics
public import SwiftSyntax
import SwiftSyntaxBuilder
public import SwiftSyntaxMacros

@main
struct BitcoinMiniscriptMacrosPlugin: CompilerPlugin {
    let providingMacros: [any Macro.Type] = [MiniscriptMacro.self]
}

/// `#miniscript("and_v(v:pk(\(key)),older(144))")`: type-checks a Miniscript string at compile time and expands to the
/// equivalent `BitcoinMiniscriptBuilder` DSL expression.
///
/// Keys, hashes and numbers can be interpolated (`\(key)`, `\(hash)`, `\(n)`) or written as literals (hex keys and
/// hashes, decimal numbers). `k` in `thresh`, `multi` and `multi_a` must be a literal, as it decides validity.
public struct MiniscriptMacro: ExpressionMacro {
    /// Swift refuses code nested more than 256 levels deep; the expansion nests at least as deep as the expression.
    static let maxNesting = 256

    public static func expansion(
        of node: some FreestandingMacroExpansionSyntax, in context: some MacroExpansionContext
    ) throws -> ExprSyntax {
        guard let literal = node.arguments.first?.expression.as(StringLiteralExprSyntax.self) else {
            throw MacroExpansionErrorMessage("#miniscript expects a string literal")
        }
        let scriptContext = try Self.scriptContext(node)

        var source = ""
        var interpolations: [ExprSyntax] = []
        for segment in literal.segments {
            switch segment {
            case .stringSegment(let text):
                source += text.content.text
            case .expressionSegment(let segment):
                guard segment.expressions.count == 1, let expression = segment.expressions.first,
                    expression.label == nil
                else {
                    throw MacroExpansionErrorMessage("#miniscript interpolations take a single unlabeled value")
                }
                source += Generator.placeholder(interpolations.count)
                interpolations.append(expression.expression.trimmed)
            }
        }

        let generator = Generator(context: scriptContext, interpolations: interpolations)
        let ast: ASTNode
        let properties: MiniscriptProperties
        do {
            guard let parsed = try ASTNode(source) else { throw ParseError.emptyExpression }
            // rust-miniscript's extension, which the DSL has no type for.
            guard !parsed.desugared.containsRawKeyHash else { throw ParseError.rawKeyHashNotAllowed }
            // Code generation recurses; check the depth first, without recursion.
            let depth = try parsed.fold { (_, children: [Int]) in 1 + (children.max() ?? 0) }
            guard depth <= maxNesting else {
                (consume parsed).tearDown()
                throw Self.tooDeep
            }
            ast = parsed
            // Type-check the whole expression with the shared rules first, for one precise error.
            properties = try generator.properties(ast)
            guard properties.type == .B else { throw ParseError.invalidTopLevelType }
        } catch let error as MacroExpansionErrorMessage where error.message == Self.tooDeep.message {
            throw error
        } catch {
            throw MacroExpansionErrorMessage("Invalid Miniscript: \(Generator.describe(error))")
        }
        let code = try generator.generate(ast).code
        guard Self.nesting(code) < maxNesting else { throw Self.tooDeep }
        if try Self.checksSanity(node) {
            for warning in generator.sanityWarnings(ast, properties) {
                context.diagnose(Diagnostic(node: literal, message: MacroExpansionWarningMessage(warning)))
            }
        }
        let contextType = scriptContext == .p2wsh ? "P2WSH" : "Tapscript"
        return "BitcoinMiniscriptBuilder.\(raw: contextType).miniscript(\(raw: code))"
    }

    static let tooDeep = MacroExpansionErrorMessage(
        "Too deeply nested for Swift code, which allows \(maxNesting) levels: parse it at run time with Miniscript(_:context:)"
    )

    /// How deeply brackets nest in generated code, which has no string literals.
    static func nesting(_ code: String) -> Int {
        var depth = 0
        var deepest = 0
        for character in code.utf8 {
            switch character {
            case UInt8(ascii: "("), UInt8(ascii: "["), UInt8(ascii: "<"):
                depth += 1
                deepest = max(deepest, depth)
            case UInt8(ascii: ")"), UInt8(ascii: "]"), UInt8(ascii: ">"): depth -= 1
            default: break
            }
        }
        return deepest
    }

    static func checksSanity(_ node: some FreestandingMacroExpansionSyntax) throws -> Bool {
        guard let argument = node.arguments.first(where: { $0.label?.text == "checkSanity" }) else { return false }
        switch argument.expression.trimmedDescription {
        case "true": return true
        case "false": return false
        default: throw MacroExpansionErrorMessage("#miniscript checkSanity must be written as true or false")
        }
    }

    static func scriptContext(_ node: some FreestandingMacroExpansionSyntax) throws -> MiniscriptContext {
        guard let argument = node.arguments.first(where: { $0.label?.text == "context" }) else { return .p2wsh }
        switch argument.expression.trimmedDescription.split(separator: ".").last {
        case "p2wsh": return .p2wsh
        case "tapscript": return .tapscript
        default: throw MacroExpansionErrorMessage("#miniscript context must be written as .p2wsh or .tapscript")
        }
    }
}

/// Generates DSL code for a parsed Miniscript.
struct Generator {
    let context: MiniscriptContext
    let interpolations: [ExprSyntax]

    static func placeholder(_ index: Int) -> String { "$\(index)" }

    var contextType: String { "BitcoinMiniscriptBuilder.\(context == .p2wsh ? "P2WSH" : "Tapscript")" }

    /// The generated code, the properties the generated DSL type declares through marker conformances, and the
    /// properties the Miniscript rules give the expression.
    struct Generated {
        var code: String
        var markers: Set<TypeModifier>
        var properties: MiniscriptProperties
    }

    // MARK: Type checking

    /// Properties by the shared rules; interpolated timelock values stand in as `1`, which can't change validity.
    func properties(_ node: ASTNode) throws -> MiniscriptProperties {
        try substituted(node).desugared.properties(in: context)
    }

    private func substituted(_ node: ASTNode) throws -> ASTNode {
        switch node {
        case .wrapper(let name, let x):
            return .wrapper(name, try substituted(x))
        case .fragment(let name, let args):
            switch name {
            case "older", "after":
                return .fragment(name, args.map { isPlaceholder($0) ? .arg("1") : $0 })
            case "thresh", "multi", "multi_a":
                if let k = args.first, isPlaceholder(k) {
                    throw MacroExpansionErrorMessage("k in \(name) must be a literal number")
                }
                return .fragment(name, try args.map { arg in try substituted(arg) })
            default:
                return .fragment(name, try args.map { arg in try substituted(arg) })
            }
        case .arg:
            return node
        }
    }

    // MARK: Sanity

    /// The sanity issues that can be known at compile time; resource limits depend on the compiled script, and are
    /// checked by `sanityIssues` at run time.
    func sanityWarnings(_ node: ASTNode, _ properties: MiniscriptProperties) -> [String] {
        var warnings = [String]()
        if !properties.isNonMalleable {
            warnings.append("Not sane: a third party could change some satisfactions (the expression is malleable)")
        }
        if !properties.needsSignature { warnings.append("Not sane: it can be satisfied without a signature") }
        if !properties.k {
            warnings.append("Not sane: a satisfaction would need both height- and time-based timelocks")
        }
        // Interpolated keys are the same key when the same expression is interpolated.
        let desugared = node.desugared
        let keys = desugared.keys.map { key in interpolation(.arg(key)) ?? key.lowercased() }
        (consume desugared).tearDown()
        if Set(keys).count < keys.count { warnings.append("Not sane: a key is used more than once") }
        return warnings
    }

    // MARK: Code generation

    func generate(_ node: ASTNode) throws -> Generated {
        let properties = try properties(node)
        let (code, markers) = try generateCode(node)
        return Generated(code: code, markers: markers, properties: properties)
    }

    private func generateCode(_ node: ASTNode) throws -> (String, Set<TypeModifier>) {
        switch node {
        case .arg("0"): return ("BitcoinMiniscriptBuilder.Zero<\(contextType)>()", [.z, .u, .d])
        case .arg("1"): return ("BitcoinMiniscriptBuilder.One<\(contextType)>()", [.z, .u])
        case .arg(let value): throw MacroExpansionErrorMessage("Expected an expression, found '\(value)'")
        case .wrapper(let name, let x): return try wrapper(name, x)
        case .fragment(let name, let args): return try fragment(name, args)
        }
    }

    private func wrapper(_ name: String, _ x: ASTNode) throws -> (String, Set<TypeModifier>) {
        var x = try generate(x)
        func keep(_ mods: TypeModifier...) -> Set<TypeModifier> { Set(mods.filter(x.markers.contains)) }
        let markers: Set<TypeModifier>
        switch name {
        case "a": markers = keep(.d, .u)
        case "s":
            x = try require(x, [.o])
            markers = keep(.d, .u)
        case "c": markers = keep(.o, .n, .d).union([.u])
        case "t": markers = keep(.z, .o, .n).union([.u])
        case "d":
            markers = context == .tapscript ? [.o, .n, .d, .u] : [.o, .n, .d]
        case "v": markers = keep(.z, .o, .n)
        case "j":
            x = try require(x, [.n])
            markers = keep(.o, .u).union([.n, .d])
        case "n": markers = keep(.z, .o, .n, .d).union([.u])
        case "l", "u":
            let o: Set<TypeModifier> = x.markers.contains(.z) ? [.o] : []
            markers = o.union(keep(.u)).union([.d])
        default: throw MacroExpansionErrorMessage("Unknown wrapper '\(name):'")
        }
        return ("BitcoinMiniscriptBuilder.\(name.uppercased())_(\(x.code))", markers)
    }

    private func fragment(_ name: String, _ args: [ASTNode]) throws -> (String, Set<TypeModifier>) {
        let type = "<\(contextType)>"
        switch name {
        case "pk_k": return ("BitcoinMiniscriptBuilder.PK_K\(type)(\(try key(args[0])))", [.o, .n, .d, .u])
        case "pk_h": return ("BitcoinMiniscriptBuilder.PK_H\(type)(\(try key(args[0])))", [.n, .d, .u])
        case "pk": return ("BitcoinMiniscriptBuilder.PK\(type)(\(try key(args[0])))", [.o, .n, .d, .u])
        case "pkh": return ("BitcoinMiniscriptBuilder.PKH\(type)(\(try key(args[0])))", [.n, .d, .u])
        case "older": return ("BitcoinMiniscriptBuilder.Older\(type)(\(try number(args[0])))", [.z])
        case "after": return ("BitcoinMiniscriptBuilder.After\(type)(\(try number(args[0])))", [.z])
        case "sha256": return ("BitcoinMiniscriptBuilder.SHA256\(type)(\(try hash(args[0], 32)))", [.o, .n, .d, .u])
        case "hash256": return ("BitcoinMiniscriptBuilder.Hash256\(type)(\(try hash(args[0], 32)))", [.o, .n, .d, .u])
        case "ripemd160":
            return ("BitcoinMiniscriptBuilder.RIPEMD160\(type)(\(try hash(args[0], 20)))", [.o, .n, .d, .u])
        case "hash160": return ("BitcoinMiniscriptBuilder.Hash160\(type)(\(try hash(args[0], 20)))", [.o, .n, .d, .u])
        case "multi", "multi_a":
            let keys = try args.dropFirst().map { arg in try key(arg) }
            let type = name == "multi" ? "Multi" : "MultiA"
            let markers: Set<TypeModifier> = name == "multi" ? [.n, .d, .u] : [.d, .u]
            return (
                "BitcoinMiniscriptBuilder.\(type)(\(([try number(args[0])] + keys).joined(separator: ", ")))", markers
            )
        case "andor":
            let x = try require(try generate(args[0]), [.d, .u])
            let (y, z) = (try generate(args[1]), try generate(args[2]))
            var markers = Set<TypeModifier>()
            if [x, y, z].allSatisfy({ $0.markers.contains(.z) }) { markers.insert(.z) }
            if x.markers.contains(.z) && y.markers.contains(.o) && z.markers.contains(.o) { markers.insert(.o) }
            if y.markers.contains(.u) && z.markers.contains(.u) { markers.insert(.u) }
            if z.markers.contains(.d) { markers.insert(.d) }
            return (call("AndOr", x, y, z), markers)
        case "and_v", "and_b":
            let (x, y) = (try generate(args[0]), try generate(args[1]))
            var markers: Set<TypeModifier> = name == "and_b" ? [.u] : []
            if x.markers.contains(.z) && y.markers.contains(.z) { markers.insert(.z) }
            if x.markers.contains(.z) && y.markers.contains(.o) { markers.insert(.o) }
            if x.markers.contains(.n) { markers.insert(.n) }
            if name == "and_v" && y.markers.contains(.u) { markers.insert(.u) }
            if name == "and_b" && x.markers.contains(.d) && y.markers.contains(.d) { markers.insert(.d) }
            return (call(name == "and_v" ? "AndV" : "AndB", x, y), markers)
        case "and_n":
            let x = try require(try generate(args[0]), [.d, .u])
            let y = try generate(args[1])
            var markers: Set<TypeModifier> = [.d]
            if x.markers.contains(.z) && y.markers.contains(.z) { markers.insert(.z) }
            if x.markers.contains(.o) && y.markers.contains(.z) { markers.insert(.o) }
            if y.markers.contains(.u) { markers.insert(.u) }
            return (call("AndN", x, y), markers)
        case "or_b":
            let x = try require(try generate(args[0]), [.d])
            let z = try require(try generate(args[1]), [.d])
            var markers: Set<TypeModifier> = [.d, .u]
            if x.markers.contains(.z) && z.markers.contains(.z) { markers.insert(.z) }
            if x.markers.contains(.z) && z.markers.contains(.o) { markers.insert(.o) }
            return (call("OrB", x, z), markers)
        case "or_c", "or_d":
            let x = try require(try generate(args[0]), [.d, .u])
            let z = try generate(args[1])
            var markers = Set<TypeModifier>()
            if x.markers.contains(.z) && z.markers.contains(.z) { markers.insert(.z) }
            if x.markers.contains(.o) && z.markers.contains(.z) { markers.insert(.o) }
            if name == "or_d" && z.markers.contains(.d) { markers.insert(.d) }
            if name == "or_d" && z.markers.contains(.u) { markers.insert(.u) }
            return (call(name == "or_c" ? "OrC" : "OrD", x, z), markers)
        case "or_i":
            let (x, z) = (try generate(args[0]), try generate(args[1]))
            var markers = Set<TypeModifier>()
            if x.markers.contains(.z) && z.markers.contains(.z) { markers.insert(.o) }
            if x.markers.contains(.u) && z.markers.contains(.u) { markers.insert(.u) }
            if x.markers.contains(.d) { markers.insert(.d) }
            return (call("OrI", x, z), markers)
        case "thresh":
            let subs = try args.dropFirst().map { arg in try require(try generate(arg), [.d, .u]) }
            var markers: Set<TypeModifier> = [.d, .u]
            if subs.allSatisfy({ $0.markers.contains(.z) }) { markers.insert(.z) }
            let k = try number(args[0])
            // The generated `Thresh(k, …)` functions take up to 20 subexpressions; beyond that, build the same
            // `Thresh_` list type a `ThreshBuilder` block produces.
            if subs.count <= 20 {
                return ("BitcoinMiniscriptBuilder.Thresh(\(([k] + subs.map(\.code)).joined(separator: ", ")))", markers)
            }
            var list = "BitcoinMiniscriptBuilder.ThreshFirst(\(subs[0].code))"
            for sub in subs.dropFirst() { list = "BitcoinMiniscriptBuilder.ThreshNext(\(list), \(sub.code))" }
            return ("BitcoinMiniscriptBuilder.Thresh_(\(k), \(list))", markers)
        default:
            throw MacroExpansionErrorMessage("Unknown fragment '\(name)'")
        }
    }

    private func call(_ type: String, _ args: Generated...) -> String {
        "BitcoinMiniscriptBuilder.\(type)(\(args.map(\.code).joined(separator: ", ")))"
    }

    /// Makes sure the generated DSL type declares `mods`, which the Miniscript rules already guarantee, by wrapping it
    /// in `VerifiedO`, `VerifiedN` or `VerifiedD` where its marker conformances can't express the property.
    private func require(_ x: Generated, _ mods: Set<TypeModifier>) throws -> Generated {
        var x = x
        for mod in [TypeModifier.o, .n, .d] where mods.contains(mod) && !x.markers.contains(mod) {
            guard x.properties.has(mod) else {
                throw MacroExpansionErrorMessage("Internal error: \(x.code) lacks a required property")
            }
            let wrapper = mod == .o ? "VerifiedO" : mod == .n ? "VerifiedN" : "VerifiedD"
            x.code = "(try! BitcoinMiniscriptBuilder.\(wrapper)(\(x.code)))"
            x.markers.insert(mod)
        }
        guard mods.isSubset(of: x.markers) else {
            throw MacroExpansionErrorMessage("Internal error: \(x.code) lacks a required property")
        }
        return x
    }

    // MARK: Arguments

    private func isPlaceholder(_ node: ASTNode) -> Bool {
        if case .arg(let value) = node, value.hasPrefix("$") { true } else { false }
    }

    private func interpolation(_ node: ASTNode) -> String? {
        guard case .arg(let value) = node, value.hasPrefix("$"), let index = Int(value.dropFirst()) else { return nil }
        return "(\(interpolations[index].trimmedDescription))"
    }

    private func key(_ node: ASTNode) throws -> String {
        if let interpolation = interpolation(node) { return interpolation }
        guard case .arg(let hex) = node, let bytes = Self.bytes(hex), bytes.count == context.keyLength else {
            let kind = context == .p2wsh ? "33-byte compressed" : "32-byte x-only"
            throw MacroExpansionErrorMessage("Expected a \(kind) public key in hex, or an interpolated PublicKey")
        }
        return "BitcoinMiniscriptBuilder.MiniscriptMacroSupport.key(\(Self.literal(bytes)), .\(context))"
    }

    private func hash(_ node: ASTNode, _ length: Int) throws -> String {
        if let interpolation = interpolation(node) { return interpolation }
        guard case .arg(let hex) = node, let bytes = Self.bytes(hex), bytes.count == length else {
            throw MacroExpansionErrorMessage("Expected a \(length)-byte hash in hex, or an interpolated [UInt8]")
        }
        return Self.literal(bytes)
    }

    private func number(_ node: ASTNode) throws -> String {
        if let interpolation = interpolation(node) { return interpolation }
        guard case .arg(let value) = node, let n = Int(value) else {
            throw MacroExpansionErrorMessage("Expected a number, or an interpolated Int")
        }
        return "\(n)"
    }

    static func bytes(_ hex: String) -> [UInt8]? {
        guard hex.count.isMultiple(of: 2) else { return nil }
        var bytes: [UInt8] = []
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        return bytes
    }

    static func literal(_ bytes: [UInt8]) -> String {
        "[" + bytes.map { "0x" + String($0, radix: 16).leftPadded(to: 2) }.joined(separator: ", ") + "]"
    }

    static func describe(_ error: any Error) -> String {
        if let error = error as? MacroExpansionErrorMessage { return error.message }
        guard let error = error as? ParseError else { return "\(error)" }
        return switch error {
        case .emptyExpression: "empty expression"
        case .missingWrapperArgument, .invalidWrapperArgument: "a wrapper must be followed by an expression"
        case .missingFragmentArguments, .invalidFragmentArguments, .invalidFragmentArgument:
            "malformed fragment arguments"
        case .unrecognizedSymbol, .unrecognizedSymbolsAtEnd: "unexpected symbols"
        case .wrongArgumentCount(let fragment): "wrong number of arguments for '\(fragment)'"
        case .unrecognizedWrapper(let name): "unknown wrapper '\(name):'"
        case .unrecognizedFragment(let name): "unknown fragment '\(name)'"
        case .invalidWrapperArgumentType: "a wrapper's argument doesn't have the required type or properties"
        case .invalidFragmentArgumentType: "a fragment's argument doesn't have the required type or properties"
        case .invalidArgumentValue: "an argument value is out of range"
        case .invalidTopLevelType: "the top-level expression must be of type B"
        case .missingProperty(let mod): "missing property '\(mod)'"
        case .invalidContext(let fragment): "'\(fragment)' isn't available in this script context"
        case .invalidScript, .unknownKeyHash: "not a Miniscript script" // Only from decoding scripts.
        case .rawKeyHashNotAllowed: "raw key hashes (expr_raw_pkh) aren't supported"
        }
    }
}

extension String {
    fileprivate func leftPadded(to length: Int) -> String {
        String(repeating: "0", count: max(0, length - count)) + self
    }
}
