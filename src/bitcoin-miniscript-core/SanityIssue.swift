/// A reason a valid Miniscript expression is not *sane*: safe and practical to use as a spending policy.
///
/// The checks are those of Bitcoin Core's `IsSane`. An expression can be valid Miniscript and still have one of these
/// issues; wallets should refuse such expressions as policies unless they specifically intend the behavior.
public enum SanityIssue: Error, Equatable, Hashable, Sendable {
    /// Some satisfactions can be changed by a third party without the signers (the "m" property doesn't hold).
    case malleable
    /// The expression can be satisfied without any signature (the "s" property doesn't hold).
    case noSignatureRequired
    /// A single satisfaction would need both height- and time-based timelocks of the same kind ("k" doesn't hold).
    case timelockMixing
    /// The same public key appears more than once.
    case duplicateKey
    /// The script is larger than the context allows: 3600 bytes in P2WSH (standardness), or what a standard
    /// transaction can spend in Tapscript.
    case scriptTooLarge(size: Int, limit: Int)
    /// P2WSH only: the script and its worst satisfaction count more than 201 operations (consensus).
    case tooManyOperations(count: Int, limit: Int)
    /// P2WSH only: the worst satisfaction has more than 100 witness elements (standardness).
    case tooManyWitnessElements(count: Int, limit: Int)
    /// The stack, with the altstack, may grow beyond 1000 elements while the script runs (consensus).
    case stackTooLarge(size: Int, limit: Int)
}

extension MiniscriptProperties {
    /// P2WSH: `MAX_STANDARD_P2WSH_SCRIPT_SIZE`.
    package static let maxP2WSHScriptSize = 3600
    /// Tapscript leaves have no size limit of their own. Following Bitcoin Core, the limit leaves room in a standard
    /// transaction (`MAX_STANDARD_TX_WEIGHT`, 400000) for a reasonable transaction body (2000) and the largest
    /// witness the script could need: 1000 stack elements of up to 65 bytes and a control block of up to 4129 bytes.
    package static let maxTapscriptSize: Int = {
        func compactSizeLength(_ n: Int) -> Int { n < 0xfd ? 1 : n <= 0xffff ? 3 : n <= 0xffff_ffff ? 5 : 9 }
        let maxStack = 1000, maxElement = 65, maxControlBlock = 33 + 32 * 128
        let maxWitness =
            compactSizeLength(maxStack) + (compactSizeLength(maxElement) + maxElement) * maxStack
            + compactSizeLength(maxControlBlock) + maxControlBlock
        let maxSize = 400_000 - 2000 - maxWitness
        return maxSize - compactSizeLength(maxSize)
    }()
    /// `MAX_OPS_PER_SCRIPT`, P2WSH only.
    package static let maxOperations = 201
    /// `MAX_STANDARD_P2WSH_STACK_ITEMS`
    package static let maxP2WSHWitnessElements = 100
    /// `MAX_STACK_SIZE`
    package static let maxStackSize = 1000

    /// The sanity checks for a top-level expression with these properties.
    ///
    /// - Parameters:
    ///   - scriptSize: The size of the compiled script in bytes.
    ///   - nonPushOperations: The number of operations in the compiled script that aren't pushes.
    ///   - keys: Every key argument of the expression, as written.
    package func sanityIssues(
        context: MiniscriptContext, scriptSize: Int, nonPushOperations: Int, keys: [String]
    ) -> [SanityIssue] {
        var issues = [SanityIssue]()
        if !isNonMalleable { issues.append(.malleable) }
        if !needsSignature { issues.append(.noSignatureRequired) }
        if !k { issues.append(.timelockMixing) }
        if Set(keys.map { $0.lowercased() }).count < keys.count { issues.append(.duplicateKey) }

        let sizeLimit = context == .p2wsh ? Self.maxP2WSHScriptSize : Self.maxTapscriptSize
        if scriptSize > sizeLimit { issues.append(.scriptTooLarge(size: scriptSize, limit: sizeLimit)) }
        if let satisfaction {
            if context == .p2wsh {
                // Every operation counts, executed or not, plus the keys of each executed CHECKMULTISIG.
                let operations = nonPushOperations + satisfaction.multisigKeys
                if operations > Self.maxOperations {
                    issues.append(.tooManyOperations(count: operations, limit: Self.maxOperations))
                }
                if satisfaction.witness > Self.maxP2WSHWitnessElements {
                    issues.append(
                        .tooManyWitnessElements(count: satisfaction.witness, limit: Self.maxP2WSHWitnessElements))
                }
            }
            // The witness is the initial stack.
            let stack = satisfaction.witness + satisfaction.peak
            if stack > Self.maxStackSize { issues.append(.stackTooLarge(size: stack, limit: Self.maxStackSize)) }
        }
        return issues
    }
}
