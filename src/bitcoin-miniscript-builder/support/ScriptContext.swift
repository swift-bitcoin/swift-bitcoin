public import BitcoinMiniscript

/// The script context of a DSL expression, as a type: ``P2WSH`` or ``Tapscript``.
///
/// Every expression carries its context in ``MiniscriptExp/Context`` and combinators require all their arguments to
/// share it, so an expression can't mix contexts. Leaves take the context as a generic parameter, which is inferred
/// inside larger expressions. When nothing else fixes it, name it: `P2WSH.PK(key)`, `PK<Tapscript>(key)`, or wrap the
/// whole expression in ``ScriptContext/miniscript(_:)``.
public protocol ScriptContext: Sendable {
    /// The context as a value, as the parser and the rest of BitcoinMiniscript take it.
    static var context: Miniscript.Context { get }
}

extension ScriptContext {
    /// Fixes the context of `exp`, so that its leaves don't need to name it.
    ///
    /// ```swift
    /// let exp = Tapscript.miniscript(AndV(V∶PK(key1), OrD(PK(key2), Older(12960))))
    /// ```
    public static func miniscript<E: MiniscriptExp>(_ exp: E) -> E where E.Context == Self { exp }
}

/// The P2WSH script context: compressed keys, `multi` but not `multi_a`.
public enum P2WSH: ScriptContext {
    public static var context: Miniscript.Context { .p2wsh }
}

/// The Tapscript script context: x-only keys, `multi_a` but not `multi`, and `d:X` has the `u` property.
public enum Tapscript: ScriptContext {
    public static var context: Miniscript.Context { .tapscript }
}

extension ScriptContext {
    /// The ``BitcoinMiniscriptBuilder/Zero`` leaf in this context.
    public typealias Zero = BitcoinMiniscriptBuilder.Zero<Self>
    /// The ``BitcoinMiniscriptBuilder/One`` leaf in this context.
    public typealias One = BitcoinMiniscriptBuilder.One<Self>
    /// The ``BitcoinMiniscriptBuilder/PK_K`` leaf in this context.
    public typealias PK_K = BitcoinMiniscriptBuilder.PK_K<Self>
    /// The ``BitcoinMiniscriptBuilder/PK_H`` leaf in this context.
    public typealias PK_H = BitcoinMiniscriptBuilder.PK_H<Self>
    /// The ``BitcoinMiniscriptBuilder/PK`` leaf in this context.
    public typealias PK = BitcoinMiniscriptBuilder.PK<Self>
    /// The ``BitcoinMiniscriptBuilder/PKH`` leaf in this context.
    public typealias PKH = BitcoinMiniscriptBuilder.PKH<Self>
    /// The ``BitcoinMiniscriptBuilder/Older`` leaf in this context.
    public typealias Older = BitcoinMiniscriptBuilder.Older<Self>
    /// The ``BitcoinMiniscriptBuilder/After`` leaf in this context.
    public typealias After = BitcoinMiniscriptBuilder.After<Self>
    /// The ``BitcoinMiniscriptBuilder/SHA256`` leaf in this context.
    public typealias SHA256 = BitcoinMiniscriptBuilder.SHA256<Self>
    /// The ``BitcoinMiniscriptBuilder/Hash256`` leaf in this context.
    public typealias Hash256 = BitcoinMiniscriptBuilder.Hash256<Self>
    /// The ``BitcoinMiniscriptBuilder/RIPEMD160`` leaf in this context.
    public typealias RIPEMD160 = BitcoinMiniscriptBuilder.RIPEMD160<Self>
    /// The ``BitcoinMiniscriptBuilder/Hash160`` leaf in this context.
    public typealias Hash160 = BitcoinMiniscriptBuilder.Hash160<Self>
}
