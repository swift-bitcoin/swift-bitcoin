import Foundation
import PackagePlugin

@main
struct GenerateMiniscriptWrapperMashups: CommandPlugin {
    func performCommand(context: PluginContext, arguments: [String]) throws {
        let target = context.package.targets.first(where: { $0.name == "BitcoinMiniscript" })!
        let fileURL = target.directoryURL.appending(path: "dsl/WrapperCombinations.swift")

        // `FileHandle(forWritingTo:)` refuses to create new files.
        FileManager.default.createFile(atPath: fileURL.path(), contents: nil)
        let fileHandle = try FileHandle(forWritingTo: fileURL)
        defer { try? fileHandle.close() }

        // Delete existing contents
        try fileHandle.truncate(atOffset: 0)

        for firstWrapper in Wrapper.allCases {
            for secondWrapper in Wrapper.allCases where firstWrapper.requires == secondWrapper.type {
                // Write wrapper mashups composed of two wrappers
                if let mashup = mashup([firstWrapper, secondWrapper]), let data = mashup.data(using: .utf8) {
                    try fileHandle.write(contentsOf: data)
                }

                // Write wrapper mashups composed of three wrappers
                for thirdWrapper in Wrapper.allCases where secondWrapper.requires == thirdWrapper.type {
                    if let mashup = mashup([firstWrapper, secondWrapper, thirdWrapper]),
                        let data = mashup.data(using: .utf8)
                    {
                        try fileHandle.write(contentsOf: data)
                    }
                }
            }
        }
    }

    /// Source code for a wrapper mashup, outermost wrapper first. `nil` when no inner expression can satisfy the
    /// requirements of every wrapper in the chain (for example `jl:`, since `l:X` never has the `n` property).
    func mashup(_ chain: [Wrapper]) -> String? {
        guard let requirements = Wrapper.innerRequirements(chain) else { return nil }
        let innermost = chain.last!
        let name = chain.map(\.rawValue).joined()
        let function = chain.map(\.wrapper).joined()
        let resultType = chain.reversed().reduce("X") { "\($1.wrapper)_<\($0)>" }
        let constraint = (["Exp\(innermost.requires)"] + requirements.map { "Mod\($0.rawValue.uppercased())" })
            .joined(separator: " & ")
        let typeName = "\(innermost.requires)" + requirements.map(\.rawValue).joined()
        let body = chain.map(\.wrapper).joined(separator: " ¦ ") + "(x)"
        return """
            /// Apply the `\(name):` Miniscript wrapper mashup to a `\(typeName)` expression.
            /// - Parameters:
            ///   - lhs: The ``\(function)(_:)`` wrapper function.
            ///   - rhs: The input ``Exp\(innermost.requires)`` expression.
            /// - Returns: The wrapped expression.
            public func ¦ <X: \(constraint)>(lhs: @escaping (_ x: X) -> \(resultType), rhs: X) -> \(resultType) { lhs(rhs) }
            /// The `\(name):` Miniscript wrapper mashup.
            /// - Parameter x: The input ``Exp\(innermost.requires)`` expression.
            /// - Returns: The wrapped expression.
            public func \(function)<X: \(constraint)>(_ x: X) -> \(resultType) { \(body) }
            \n
            """
    }
}

/// Represents a Miniscript wrapper (identity).
enum Wrapper: String, CaseIterable {
    case a, s, c, d, v, j, n, t, l, u

    /// The wrapper in uppercase form.
    var wrapper: String {
        self.rawValue.uppercased()
    }

    /// The required expression type for this wrapper.
    var requires: ExpType {
        switch self {
        case .a, .s, .v, .j, .n, .l, .u:
            .B
        case .c:
            .K
        case .d, .t:
            .V
        }
    }

    /// The property this wrapper requires of its argument, besides its type (`s:` needs `Bo`, `d:` needs `Vz`, `j:` needs `Bn`).
    var requiredMod: Mod? {
        switch self {
        case .s: .o
        case .d: .z
        case .j: .n
        default: nil
        }
    }

    /// The resulting expression type after applying this wrapper.
    var type: ExpType {
        switch self {
        case .a, .s:
            .W
        case .c, .d, .j, .n, .t, .l, .u:
            .B
        case .v:
            .V
        }
    }

    /// When the wrapped expression has `mod`. Must mirror the conditional conformances in `Wrapper.swift`.
    func output(_ mod: Mod) -> ModRule {
        switch (self, mod) {
        case (.a, .d), (.s, .d): .from(.d)
        case (.a, .u), (.s, .u): .from(.u)
        case (.a, _), (.s, _): .never

        case (.c, .z): .never
        case (.c, .u): .always
        case (.c, let m): .from(m)

        case (.t, .d): .never  // t:X = and_v(X,1), and and_v is never d
        case (.t, .u): .always
        case (.t, let m): .from(m)

        case (.d, .z), (.d, .u): .never  // d:X is u only in Tapscript; the DSL targets P2WSH
        case (.d, _): .always

        case (.v, .d), (.v, .u): .never
        case (.v, let m): .from(m)

        case (.j, .n), (.j, .d): .always
        case (.j, .z): .never
        case (.j, let m): .from(m)

        case (.n, .u): .always
        case (.n, let m): .from(m)

        case (.l, .d), (.u, .d): .always
        case (.l, .o), (.u, .o): .from(.z)
        case (.l, .u), (.u, .u): .from(.u)
        case (.l, _), (.u, _): .never
        }
    }

    /// The properties the innermost expression of `chain` (outermost wrapper first) must have, or `nil` if the chain can never be valid.
    static func innerRequirements(_ chain: [Wrapper]) -> [Mod]? {
        var requirements = Set<Mod>()
        for (i, wrapper) in chain.enumerated() {
            guard var needed = wrapper.requiredMod else { continue }
            var satisfied = false
            for inner in chain[(i + 1)...] {
                switch inner.output(needed) {
                case .always: satisfied = true
                case .never: return nil
                case .from(let mod): needed = mod
                }
                if satisfied { break }
            }
            if !satisfied { requirements.insert(needed) }
        }
        return Mod.allCases.filter(requirements.contains)
    }
}

/// A Miniscript type property.
enum Mod: String, CaseIterable {
    case z, o, n, d, u
}

/// How a wrapper derives one of its properties.
enum ModRule {
    case always, never
    case from(Mod)
}

/// A Miniscript expression type.
enum ExpType: String {
    case B, W, K, V
}
