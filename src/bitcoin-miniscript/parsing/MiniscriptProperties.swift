public struct MiniscriptProperties {
    init(
        _ type: ExpressionType, _ mods: Set<TypeModifier>, olderBlocks: Bool = false, olderSeconds: Bool = false,
        afterBlocks: Bool = false, afterSeconds: Bool = false, noTimelockMixing: Bool = true
    ) {
        self.type = type
        self.mods = mods
        self.olderBlocks = olderBlocks
        self.olderSeconds = olderSeconds
        self.afterBlocks = afterBlocks
        self.afterSeconds = afterSeconds
        self.noTimelockMixing = noTimelockMixing
    }

    public let type: ExpressionType
    public let mods: Set<TypeModifier>

    let olderBlocks: Bool
    let olderSeconds: Bool
    let afterBlocks: Bool
    let afterSeconds: Bool
    let noTimelockMixing: Bool

    /// Whether satisfying both expressions together would require mixing height- and time-based timelocks of the same kind.
    func timelocksConflict(with other: Self) -> Bool {
        (olderBlocks && other.olderSeconds) || (olderSeconds && other.olderBlocks)
            || (afterBlocks && other.afterSeconds) || (afterSeconds && other.afterBlocks)
    }

    /// "k" No timelock mixing. No single satisfaction of this expression requires both a height-based and a time-based timelock of the same kind (relative or absolute). Mixing is only illegal within `and` combinators and `thresh` with `k >= 2`; `or` branches may use different kinds. If the miniscript does not have the "k" property, the miniscript template will not match the user expectation of the corresponding spending policy.
    public var k: Bool { noTimelockMixing }
}
