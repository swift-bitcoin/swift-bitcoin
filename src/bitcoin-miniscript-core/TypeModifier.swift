/// A property of a Miniscript expression.
///
/// Correctness properties (`z`, `o`, `n`, `d`, `u`) determine where an expression may appear; malleability properties
/// (`s`, `f`, `e`) determine whether its satisfactions can be changed by a third party.
public enum TypeModifier: Sendable {
    /// Zero-arg: always consumes exactly 0 stack elements.
    case z
    /// One-arg: always consumes exactly 1 stack element.
    case o
    /// Nonzero: never needs a zero top stack element to be satisfied.
    case n
    /// Dissatisfiable: a dissatisfaction can be constructed without a signature.
    case d
    /// Unit: when satisfied, puts exactly 1 on the stack.
    case u
    /// Signed: every satisfaction requires a signature.
    case s
    /// Forced: every dissatisfaction (if any) requires a signature.
    case f
    /// Expressive: a unique unconditional dissatisfaction, and every conditional dissatisfaction (if any) requires a
    /// signature.
    case e
}
