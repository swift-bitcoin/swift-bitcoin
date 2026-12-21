public import struct BitcoinCrypto.PublicKey

extension Miniscript {
    /// The script context a Miniscript is used in. Miniscript is only defined inside `wsh()` (BIP 382) and `tr()`
    /// (BIP 386) descriptors.
    public enum Context: Sendable, Equatable {
        /// Pay-to-witness-script-hash (segwit v0).
        case p2wsh
        /// Tapscript (BIP 342), the leaf scripts of a taproot output.
        case tapscript

        /// Encoding of keys in scripts and Miniscript strings: 33-byte compressed keys in P2WSH, 32-byte x-only keys in
        /// Tapscript.
        func keyData(_ key: PublicKey) -> [UInt8] {
            switch self {
            case .p2wsh: key.compressedData!
            case .tapscript: Array(key.xOnlyData)
            }
        }

        /// Parses a key in this context's encoding.
        func key(_ data: [UInt8]) -> PublicKey? {
            switch self {
            case .p2wsh: PublicKey(compressed: data)
            case .tapscript: PublicKey(xOnly: data)
            }
        }
    }
}

/// The script context of a DSL expression, as a type: ``P2WSH`` or ``Tapscript``.
///
/// Every expression carries its context in ``MiniscriptExp/Context`` and combinators require all their arguments to
/// share it, so an expression can't mix contexts. Leaves take the context as a generic parameter, which is inferred
/// inside larger expressions. When nothing else fixes it, name it: `P2WSH.PK(key)`, `PK<Tapscript>(key)`, or wrap the
/// whole expression in ``ScriptContext/miniscript(_:)``.
public protocol ScriptContext: Sendable {
    static var context: Miniscript.Context { get }
}

extension ScriptContext {
    /// Fixes the context of `exp`, so that its leaves don't need to name it.
    ///
    /// ```swift
    /// let exp = Tapscript.miniscript(AndV(V ¦ PK(key1), OrD(PK(key2), Older(12960))))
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

// Leaves in a given context, such as `Tapscript.PK(key)`.
extension ScriptContext {
    public typealias Zero = BitcoinMiniscript.Zero<Self>
    public typealias One = BitcoinMiniscript.One<Self>
    public typealias PK_K = BitcoinMiniscript.PK_K<Self>
    public typealias PK_H = BitcoinMiniscript.PK_H<Self>
    public typealias PK = BitcoinMiniscript.PK<Self>
    public typealias PKH = BitcoinMiniscript.PKH<Self>
    public typealias Older = BitcoinMiniscript.Older<Self>
    public typealias After = BitcoinMiniscript.After<Self>
    public typealias SHA256 = BitcoinMiniscript.SHA256<Self>
    public typealias Hash256 = BitcoinMiniscript.Hash256<Self>
    public typealias RIPEMD160 = BitcoinMiniscript.RIPEMD160<Self>
    public typealias Hash160 = BitcoinMiniscript.Hash160<Self>
}
