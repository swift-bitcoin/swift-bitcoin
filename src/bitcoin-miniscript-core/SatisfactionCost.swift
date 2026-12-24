/// The worst-case resources one satisfaction or dissatisfaction of an expression needs when the script runs.
///
/// Costs compose like the script does: ``then(_:)`` runs one part after another, and ``worst(_:_:)`` takes whichever
/// of two alternatives costs more in each dimension, so the result is always an upper bound.
package struct SatisfactionCost: Equatable, Sendable {
    package init(witness: Int = 0, size: Int = 0, net: Int, peak: Int, multisigKeys: Int = 0) {
        self.witness = witness
        self.size = size
        self.net = net
        self.peak = peak
        self.multisigKeys = multisigKeys
    }

    /// Witness stack elements provided for this part of the script.
    package var witness: Int
    /// Serialized size in bytes of those witness elements, each with its length prefix, as Bitcoin Core counts it:
    /// signatures at their largest (73 bytes in P2WSH, 66 in Tapscript).
    package var size: Int
    /// Change in the number of elements on the stack (and altstack) after this part runs.
    package var net: Int
    /// Highest number of elements above the starting height while this part runs.
    package var peak: Int
    /// Keys of executed `CHECKMULTISIG` operations, which count towards the P2WSH limit of 201 operations.
    package var multisigKeys: Int

    /// Nothing: no witness elements and no operations.
    package static let empty = Self(net: 0, peak: 0)

    /// An operation that changes the number of stack elements by `delta`; a push is `op(1)`.
    package static func op(_ delta: Int) -> Self { Self(net: delta, peak: max(0, delta)) }

    /// `n` witness elements of `size` bytes in all, consumed by the operations that follow.
    package static func witness(_ n: Int, size: Int) -> Self { Self(witness: n, size: size, net: 0, peak: 0) }

    /// This part, followed by `next`.
    package func then(_ next: Self) -> Self {
        Self(
            witness: witness + next.witness, size: size + next.size, net: net + next.net,
            peak: max(peak, net + next.peak),
            multisigKeys: multisigKeys + next.multisigKeys)
    }

    /// This part, followed by `next` if it is possible.
    package func then(_ next: Self?) -> Self? { next.map(then) }

    /// The more expensive of two alternatives, dimension by dimension.
    package static func worst(_ a: Self?, _ b: Self?) -> Self? {
        guard let a else { return b }
        guard let b else { return a }
        return Self(
            witness: max(a.witness, b.witness), size: max(a.size, b.size), net: max(a.net, b.net),
            peak: max(a.peak, b.peak),
            multisigKeys: max(a.multisigKeys, b.multisigKeys))
    }
}

extension Optional where Wrapped == SatisfactionCost {
    /// Sequencing where either part may be impossible (`nil`).
    package func then(_ next: SatisfactionCost?) -> SatisfactionCost? {
        guard let self, let next else { return nil }
        return self.then(next)
    }
}
