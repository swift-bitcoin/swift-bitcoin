public import BitcoinMiniscript

public import struct BitcoinBase.Script

/// Generic miniscript expression.
///
/// Every miniscript expression has one of four basic types: ``ExpB``, ``ExpK``, ``ExpV``, ``ExpW``.
///
/// The basic type, and every requirement a fragment or wrapper places on its arguments, is checked at compile time.
/// Properties (`z`, `o`, `n`, `d`, `u`) are available at compile time through the marker protocols (``ModZ``, ``ModO``,
/// ``ModN``, ``ModD``, ``ModU``) wherever the rule is a plain conjunction. Swift cannot express the either-or rules of
/// the type system as conformances, so ``properties`` always reports the complete set, and ``VerifiedO``,
/// ``VerifiedN`` and ``VerifiedD`` turn a property that only ``properties`` knows about into a marker.
public protocol MiniscriptExp: Sendable, CustomStringConvertible {
    /// The script context, ``P2WSH`` or ``Tapscript``. All subexpressions share it.
    associatedtype Context: ScriptContext

    /// The script this expression compiles to, as operations.
    var compiled: [Script.Operation] { get }

    /// The complete type and properties of this expression, including the "k" (no timelock mixing) property.
    var properties: MiniscriptProperties { get }
}

extension MiniscriptExp {
    /// The script context of this expression, as a value.
    public var context: Miniscript.Context { Context.context }

    /// Applies a Miniscript type rule. The DSL's generic constraints guarantee the rule's requirements, so a failure
    /// is a bug in the DSL.
    func derive(_ rule: () throws(ParseError) -> MiniscriptProperties) -> MiniscriptProperties {
        do {
            return try rule()
        } catch {
            preconditionFailure("Invalid Miniscript built with the DSL: \(description) (\(error))")
        }
    }
}
