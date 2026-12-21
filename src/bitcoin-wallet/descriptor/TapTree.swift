public import struct BitcoinMiniscript.Miniscript

extension Descriptor {
    /// The script tree of a `tr()` descriptor: a Tapscript Miniscript expression in each leaf, `{A,B}` for a branch.
    public indirect enum TapTree: Equatable, Sendable, CustomStringConvertible {
        case leaf(Miniscript)
        case branch(TapTree, TapTree)

        /// The leaves from left to right.
        public var leaves: [Miniscript] {
            var leaves = [Miniscript]()
            var pending = [self]
            while let tree = pending.popLast() {
                switch tree {
                case .leaf(let miniscript): leaves.append(miniscript)
                case .branch(let left, let right): pending += [right, left]
                }
            }
            return leaves
        }

        public var description: String {
            switch self {
            case .leaf(let miniscript): "\(miniscript)"
            case .branch(let left, let right): "{\(left),\(right)}"
            }
        }
    }
}
