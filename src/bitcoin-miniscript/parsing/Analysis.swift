public import BitcoinMiniscriptCore

public import struct BitcoinBase.Script

extension Miniscript {
    /// Worst-case resources spending the expression uses.
    public var resources: ResourceUsage { .init(properties, compiled) }

    /// The type, properties and costs of the expression and of each of its subexpressions, like the analysis on the
    /// [Miniscript reference page](https://bitcoin.sipa.be/miniscript/). Print it for a readable report.
    public var analysis: Analysis {
        // The tree type-checked when the expression was created.
        let nodes = (try? tree.root.analyzed(in: context)) ?? []
        return Analysis(
            context: context, script: compiled, resources: resources, sanityIssues: sanityIssues,
            subexpressions: nodes.map { .init(depth: $0.depth, expression: $0.label, properties: $0.properties) })
    }

    /// See ``Miniscript/analysis``.
    public struct Analysis: Sendable, CustomStringConvertible {
        /// A subexpression, in desugared form: `pk(K)` appears as `c:` above `pk_k(K)`.
        public struct Subexpression: Sendable {
            /// How many levels below the top-level expression it is.
            public let depth: Int
            /// The fragment with its arguments that aren't subexpressions (`pk_k(K)`, `thresh(2)`, `and_v`), or the
            /// wrapper (`v:`).
            public let expression: String
            /// The subexpression's type and properties.
            public let properties: MiniscriptProperties
        }

        /// The script context of the expression.
        public let context: Context
        /// The expression's script, as operations.
        public let script: [Script.Operation]
        /// Worst-case resources spending the expression uses.
        public let resources: ResourceUsage
        /// Reasons the expression isn't safe or practical to use as a spending policy; empty when it is sane.
        public let sanityIssues: [SanityIssue]
        /// Every subexpression, the top-level expression first, each followed by its own subexpressions.
        public let subexpressions: [Subexpression]

        /// A readable report: the script size, the satisfaction and dissatisfaction costs, the sanity issues, and each
        /// subexpression with its properties, indented by depth.
        public var description: String {
            var lines = [String]()
            func witness(_ label: String, _ witness: ResourceUsage.Witness?) {
                guard let witness else {
                    lines.append("\(label): impossible")
                    return
                }
                lines.append(
                    "\(label): \(witness.elements) elements, \(witness.size) bytes; stack \(witness.stack)"
                        + (context == .p2wsh ? "; \(witness.operations) operations" : ""))
            }
            lines.append("Script: \(resources.scriptSize) bytes")
            witness("Satisfaction", resources.satisfaction)
            witness("Dissatisfaction", resources.dissatisfaction)
            lines.append(
                sanityIssues.isEmpty ? "Sane" : "Not sane: \(sanityIssues.map { "\($0)" }.joined(separator: ", "))")
            for node in subexpressions {
                let indent = String(repeating: "  ", count: node.depth)
                lines.append("\(indent)[\(node.properties.summary)] \(node.expression)")
            }
            return lines.joined(separator: "\n")
        }
    }
}

extension MiniscriptProperties {
    /// The type and its properties in the specification's notation, such as `Bondusem`: `m` for non-malleable, `k`
    /// for no timelock mixing.
    var summary: String {
        let order: [TypeModifier] = [.z, .o, .n, .d, .u, .s, .f, .e]
        let mods = order.filter(mods.contains).map { "\($0)" }.joined()
        return "\(type)\(mods)\(isNonMalleable ? "m" : "")\(k ? "k" : "")"
    }
}
