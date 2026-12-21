extension Descriptor {
    /// The script tree of a `tr()` descriptor: a Tapscript Miniscript expression in each leaf, `{A,B}` for a branch.
    public indirect enum TapTree: Equatable, Sendable, CustomStringConvertible {
        case leaf(DescriptorMiniscript)
        case branch(TapTree, TapTree)

        /// The leaves from left to right.
        public var leaves: [DescriptorMiniscript] {
            var leaves = [DescriptorMiniscript]()
            var pending = [self]
            while let tree = pending.popLast() {
                switch tree {
                case .leaf(let miniscript): leaves.append(miniscript)
                case .branch(let left, let right): pending += [right, left]
                }
            }
            return leaves
        }

        /// The tree with the same shape, and each leaf replaced.
        func mappingLeaves(_ transform: (DescriptorMiniscript) throws(DescriptorError) -> DescriptorMiniscript)
            throws(DescriptorError) -> TapTree
        {
            switch self {
            case .leaf(let miniscript): .leaf(try transform(miniscript))
            case .branch(let left, let right):
                .branch(try left.mappingLeaves(transform), try right.mappingLeaves(transform))
            }
        }

        public var description: String {
            switch self {
            case .leaf(let miniscript): "\(miniscript)"
            case .branch(let left, let right): "{\(left),\(right)}"
            }
        }
    }
}
