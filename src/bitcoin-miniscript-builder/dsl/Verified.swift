public import BitcoinMiniscript

public import struct BitcoinBase.Script

// Swift allows a single conditional conformance per protocol, so where a Miniscript rule says a property holds under
// one of several conditions, the DSL declares only one of them. These wrappers check the property against the
// complete rules (``MiniscriptExp/properties``) when constructed and then provide the marker. They add nothing to the
// Miniscript or the script.

/// Claims the `o` property for an expression whose `o` the DSL can't prove at compile time.
///
/// For example `and_v(v:pk(key),0)` is `o` because `oX·zY`, but ``AndV`` only declares `zX·oY`:
/// ```swift
/// let exp = P2WSH.miniscript(S∶(try VerifiedO(AndV(V∶PK(key), Zero()))))
/// ```
public struct VerifiedO<X: MiniscriptExp>: MiniscriptExp, ModO {
    public typealias Context = X.Context

    /// - Throws: `ParseError.missingProperty(_:)` if `x` is not `o`.
    public init(_ x: X) throws(ParseError) {
        guard x.properties.mods.contains(.o) else { throw .missingProperty(.o) }
        self.x = x
    }
    let x: X

    public var compiled: [Script.Operation] { x.compiled }
    public var description: String { x.description }
    public var properties: MiniscriptProperties { x.properties }
}

extension VerifiedO: ExpBKV where X: ExpBKV {}
extension VerifiedO: ExpB where X: ExpB {}
extension VerifiedO: ExpK where X: ExpK {}
extension VerifiedO: ExpV where X: ExpV {}
extension VerifiedO: ExpW where X: ExpW {}
extension VerifiedO: ModZ where X: ModZ {}
extension VerifiedO: ModN where X: ModN {}
extension VerifiedO: ModD where X: ModD {}
extension VerifiedO: ModU where X: ModU {}

/// Claims the `n` property for an expression whose `n` the DSL can't prove at compile time.
///
/// For example `and_v(v:1,pk(key))` is `n` because `zX·nY`, but ``AndV`` only declares `nX`.
public struct VerifiedN<X: MiniscriptExp>: MiniscriptExp, ModN {
    public typealias Context = X.Context

    /// - Throws: `ParseError.missingProperty(_:)` if `x` is not `n`.
    public init(_ x: X) throws(ParseError) {
        guard x.properties.mods.contains(.n) else { throw .missingProperty(.n) }
        self.x = x
    }
    let x: X

    public var compiled: [Script.Operation] { x.compiled }
    public var description: String { x.description }
    public var properties: MiniscriptProperties { x.properties }
}

extension VerifiedN: ExpBKV where X: ExpBKV {}
extension VerifiedN: ExpB where X: ExpB {}
extension VerifiedN: ExpK where X: ExpK {}
extension VerifiedN: ExpV where X: ExpV {}
extension VerifiedN: ExpW where X: ExpW {}
extension VerifiedN: ModZ where X: ModZ {}
extension VerifiedN: ModO where X: ModO {}
extension VerifiedN: ModD where X: ModD {}
extension VerifiedN: ModU where X: ModU {}

/// Claims the `d` property for an expression whose `d` the DSL can't prove at compile time.
///
/// For example `or_i(pk(key),0)` is `d` because `dZ`, but ``OrI`` only declares `dX`.
public struct VerifiedD<X: MiniscriptExp>: MiniscriptExp, ModD {
    public typealias Context = X.Context

    /// - Throws: `ParseError.missingProperty(_:)` if `x` is not `d`.
    public init(_ x: X) throws(ParseError) {
        guard x.properties.mods.contains(.d) else { throw .missingProperty(.d) }
        self.x = x
    }
    let x: X

    public var compiled: [Script.Operation] { x.compiled }
    public var description: String { x.description }
    public var properties: MiniscriptProperties { x.properties }
}

extension VerifiedD: ExpBKV where X: ExpBKV {}
extension VerifiedD: ExpB where X: ExpB {}
extension VerifiedD: ExpK where X: ExpK {}
extension VerifiedD: ExpV where X: ExpV {}
extension VerifiedD: ExpW where X: ExpW {}
extension VerifiedD: ModZ where X: ModZ {}
extension VerifiedD: ModO where X: ModO {}
extension VerifiedD: ModN where X: ModN {}
extension VerifiedD: ModU where X: ModU {}
