/// Worst-case resources an expression uses when it is spent, the figures behind its resource-limit
/// ``SanityIssue``s and fee estimates.
public struct ResourceUsage: Equatable, Sendable {
    /// The worst-case witness for one way of running the script: satisfying or dissatisfying it.
    public struct Witness: Equatable, Sendable {
        /// Witness stack elements, the script itself not included.
        public let elements: Int
        /// Serialized size in bytes of those elements, each with its length prefix, with signatures at their largest
        /// (73 bytes in P2WSH, 66 in Tapscript). The element count's own prefix and the script aren't included.
        public let size: Int
        /// The most elements on the stack and altstack at once while the script runs, witness included.
        public let stack: Int
        /// Operations that count towards the P2WSH limit of 201: every operation that isn't a push, executed or
        /// not, plus the keys of each `CHECKMULTISIG` that runs.
        public let operations: Int
    }

    /// The size of the script in bytes.
    public let scriptSize: Int
    /// The largest satisfaction; `nil` if the expression can't be satisfied.
    public let satisfaction: Witness?
    /// The largest dissatisfaction anyone can produce; `nil` if there is none. Hash dissatisfactions don't count:
    /// nobody can show that a value isn't a preimage.
    public let dissatisfaction: Witness?

    package init(_ properties: MiniscriptProperties, scriptSize: Int, nonPushOperations: Int) {
        func witness(_ cost: SatisfactionCost?) -> Witness? {
            cost.map {
                Witness(
                    elements: $0.witness, size: $0.size, stack: $0.witness + $0.peak,
                    operations: nonPushOperations + $0.multisigKeys)
            }
        }
        self.scriptSize = scriptSize
        satisfaction = witness(properties.satisfaction)
        dissatisfaction = witness(properties.dissatisfaction)
    }
}
