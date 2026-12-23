public import BitcoinMiniscript
import Crypto

public import struct BitcoinBase.Script
public import struct BitcoinCrypto.Hash160 // internal
public import struct BitcoinCrypto.PublicKey
public import typealias BitcoinCrypto.RIPEMD160 // internal
public import typealias BitcoinCrypto.SHA256 // internal
public import struct BitcoinCrypto.SHA256d // internal

// Marker conformances (`ModZ`, `ModO`, …) are only declared where the Miniscript rule is a plain conjunction of the
// children's properties. Where the rule is a disjunction, such as `o` for `and_v(X,Y)` being `zX·oY or oX·zY`, Swift
// allows only one conditional conformance, so one alternative is declared and the others are still reported by
// `properties`. Use ``VerifiedO``, ``VerifiedN`` or ``VerifiedD`` to claim such a property.

/// Semantics: `false`; Miniscript: `0`;  BitcoinScript: `0`
public struct Zero<Context: ScriptContext>: ExpB, ModZ, ModU, ModD {
    /// Creates `0`.
    public init() {}

    public var compiled: [Script.Operation] {
        [.zero]
    }

    public var description: String { "0" }

    public var properties: MiniscriptProperties { .zero }
}

/// Semantics: `true`; Miniscript: `1`; BitcoinScript: `1`.
public struct One<Context: ScriptContext>: ExpB, ModZ, ModU {
    /// Creates `1`.
    public init() {}

    public var compiled: [Script.Operation] {
        [.constant(1)]
    }

    public var description: String { "1" }

    public var properties: MiniscriptProperties { .one }
}

/// Semantics: `check(key)`; Miniscript: `pk_k(key)`; BitcoinScript: `<key>`.
public struct PK_K<Context: ScriptContext>: ExpK, ModO, ModN, ModD, ModU {
    /// Creates `pk_k(key)`.
    public init(_ key: PublicKey) { self.key = key }
    let key: PublicKey

    public var compiled: [Script.Operation] {
        [.pushBytes(context.keyData(key))]
    }

    public var description: String {
        "pk_k(\(context.keyData(key).hex))"
    }

    public var properties: MiniscriptProperties { .pkK(in: context) }
}

/// Semantics: `check(key)`; Miniscript: `pk_h(key)`; BitcoinScript: `DUP HASH160 <HASH160(key)> EQUALVERIFY`.
public struct PK_H<Context: ScriptContext>: ExpK, ModN, ModD, ModU {
    /// Creates `pk_h(key)`.
    public init(_ key: PublicKey) { self.key = key }
    let key: PublicKey

    public var compiled: [Script.Operation] {
        let hash = [UInt8](BitcoinCrypto::Hash160.hash(data: context.keyData(key)))
        return [.dup, .hash160, .pushBytes(hash), .equalVerify]
    }

    public var description: String {
        "pk_h(\(context.keyData(key).hex))"
    }

    public var properties: MiniscriptProperties { .pkH(in: context) }
}

/// Semantics: `check(key)`; Miniscript: `pk(key) = c:pk_k(key)`; BitcoinScript: `<key> CHECKSIG`.
public struct PK<Context: ScriptContext>: ExpB, ModO, ModN, ModD, ModU {
    /// Creates `pk(key)`.
    public init(_ key: PublicKey) { self.key = key }
    let key: PublicKey
    public var compiled: [Script.Operation] { C_(PK_K<Context>(key)).compiled }

    public var description: String {
        "pk(\(context.keyData(key).hex))"
    }

    public var properties: MiniscriptProperties { C_(PK_K<Context>(key)).properties }
}

/// Semantics: `check(key)`; Miniscript: `pkh(key) = c:pk_h(key)`; BitcoinScript: `DUP HASH160 <HASH160(key)> EQUALVERIFY CHECKSIG`.
public struct PKH<Context: ScriptContext>: ExpB, ModN, ModD, ModU {
    /// Creates `pkh(key)`.
    public init(_ key: PublicKey) { self.key = key }
    let key: PublicKey
    public var compiled: [Script.Operation] { C_(PK_H<Context>(key)).compiled }

    public var description: String {
        "pkh(\(context.keyData(key).hex))"
    }

    public var properties: MiniscriptProperties { C_(PK_H<Context>(key)).properties }
}

/// Semantics: `nSequence ≥ n (and compatible)`; Miniscript: `older(n)`; BitcoinScript: `<n> CHECKSEQUENCEVERIFY`.
public struct Older<Context: ScriptContext>: ExpB, ModZ {
    /// - Precondition: `1 ≤ n < 2^31`.
    public init(_ n: Int) {
        precondition(MiniscriptProperties.timelockRange.contains(n))
        self.n = n
    }
    let n: Int

    public var compiled: [Script.Operation] {
        [.encodeMinimally(n), .checkSequenceVerify]
    }

    public var description: String {
        "older(\(n))"
    }

    public var properties: MiniscriptProperties { derive { () throws(ParseError) in try .older(n) } }
}

/// Semantics: `nLockTime ≥ n (and compatible)`; Miniscript: `after(n)`; BitcoinScript: `<n> CHECKLOCKTIMEVERIFY`.
public struct After<Context: ScriptContext>: ExpB, ModZ {
    /// - Precondition: `1 ≤ n < 2^31`.
    public init(_ n: Int) {
        precondition(MiniscriptProperties.timelockRange.contains(n))
        self.n = n
    }
    let n: Int

    public var compiled: [Script.Operation] {
        [.encodeMinimally(n), .checkLocktimeVerify]
    }

    public var description: String {
        "after(\(n))"
    }

    public var properties: MiniscriptProperties { derive { () throws(ParseError) in try .after(n) } }
}

/// Semantics: `len(x) = 32 and SHA256(x) = h`; Miniscript: `sha256(h)`; BitcoinScript: `SIZE <32> EQUALVERIFY SHA256 <h> EQUAL`.
public struct SHA256<Context: ScriptContext>: ExpB, ModO, ModN, ModD, ModU {
    /// Creates `sha256(h)`.
    ///
    /// - Precondition: `h` is 32 bytes long.
    public init(_ h: [UInt8]) {
        precondition(h.count == BitcoinCrypto::SHA256.Digest.byteCount)
        self.h = h
    }
    let h: [UInt8]

    public var compiled: [Script.Operation] {
        [.size, .encodeMinimally(0x20), .equalVerify, .sha256, .pushBytes(h), .equal]
    }

    public var description: String {
        "sha256(\(h.hex))"
    }

    public var properties: MiniscriptProperties { .hash }
}

/// Semantics: `len(x) = 32 and HASH256(x) = h`; Miniscript: `hash256(h)`; BitcoinScript: `SIZE <32> EQUALVERIFY HASH256 <h> EQUAL`.
public struct Hash256<Context: ScriptContext>: ExpB, ModO, ModN, ModD, ModU {
    /// Creates `hash256(h)`.
    ///
    /// - Precondition: `h` is 32 bytes long.
    public init(_ h: [UInt8]) {
        precondition(h.count == BitcoinCrypto::SHA256d.Digest.byteCount)
        self.h = h
    }

    let h: [UInt8]

    public var compiled: [Script.Operation] {
        [.size, .encodeMinimally(0x20), .equalVerify, .hash256, .pushBytes(h), .equal]
    }

    public var description: String {
        "hash256(\(h.hex))"
    }

    public var properties: MiniscriptProperties { .hash }
}

/// Semantics: `len(x) = 32 and RIPEMD160(x) = h`; Miniscript: `ripemd160(h)`; BitcoinScript: `SIZE <32> EQUALVERIFY RIPEMD160 <h> EQUAL`.
public struct RIPEMD160<Context: ScriptContext>: ExpB, ModO, ModN, ModD, ModU {
    /// Creates `ripemd160(h)`.
    ///
    /// - Precondition: `h` is 20 bytes long.
    public init(_ h: [UInt8]) {
        precondition(h.count == BitcoinCrypto::RIPEMD160.Digest.byteCount)
        self.h = h
    }

    let h: [UInt8]

    public var compiled: [Script.Operation] {
        [.size, .encodeMinimally(0x20), .equalVerify, .ripemd160, .pushBytes(h), .equal]
    }

    public var description: String {
        "ripemd160(\(h.hex))"
    }

    public var properties: MiniscriptProperties { .hash }
}

/// Semantics: `len(x) = 32 and HASH160(x) = h`; Miniscript: `hash160(h)`; BitcoinScript: `SIZE <32> EQUALVERIFY HASH160 <h> EQUAL`.
public struct Hash160<Context: ScriptContext>: ExpB, ModO, ModN, ModD, ModU {
    /// Creates `hash160(h)`.
    ///
    /// - Precondition: `h` is 20 bytes long.
    public init(_ h: [UInt8]) {
        precondition(h.count == BitcoinCrypto::Hash160.Digest.byteCount)
        self.h = h
    }

    let h: [UInt8]

    public var compiled: [Script.Operation] {
        [.size, .encodeMinimally(0x20), .equalVerify, .hash160, .pushBytes(h), .equal]
    }

    public var description: String {
        "hash160(\(h.hex))"
    }

    public var properties: MiniscriptProperties { .hash }
}

/// Semantics: `(X and Y) or Z`; Miniscript: `andor(X,Y,Z)`; BitcoinScript: `[X] NOTIF [Z] ELSE [Y] ENDIF`.
///
/// `o` when `zX·oY·oZ` (declared) or `oX·zY·zZ` (use ``VerifiedO``).
public struct AndOr<X: ExpB & ModD & ModU, Y: ExpBKV, Z: ExpBKV>: ExpBKV
where Y.Context == X.Context, Z.Context == X.Context {
    public typealias Context = X.Context

    private init(x: X, y: Y, z: Z) {
        self.x = x
        self.y = y
        self.z = z
    }

    let x: X
    let y: Y
    let z: Z

    public var compiled: [Script.Operation] {
        x.compiled + [.notIf] + z.compiled + [.else] + y.compiled + [.endIf]
    }

    public var description: String {
        "andor(\(x),\(y),\(z))"
    }

    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .andOr(x.properties, y.properties, z.properties) }
    }
}

extension AndOr: ExpB where Y: ExpB, Z: ExpB {
    /// Creates `andor(x,y,z)`.
    public init(_ x: X, _ y: Y, _ z: Z) { self.init(x: x, y: y, z: z) }
}

extension AndOr: ExpK where Y: ExpK, Z: ExpK {
    /// Creates `andor(x,y,z)`.
    public init(_ x: X, _ y: Y, _ z: Z) { self.init(x: x, y: y, z: z) }
}

extension AndOr: ExpV where Y: ExpV, Z: ExpV {
    /// Creates `andor(x,y,z)`.
    public init(_ x: X, _ y: Y, _ z: Z) { self.init(x: x, y: y, z: z) }
}

extension AndOr: ModZ where X: ModZ, Y: ModZ, Z: ModZ {}
extension AndOr: ModO where X: ModZ, Y: ModO, Z: ModO {}
extension AndOr: ModU where Y: ModU, Z: ModU {}
extension AndOr: ModD where Z: ModD {}

/// Semantics: `X and Y`; Miniscript: `and_v(X,Y)`; Bitcoin Script: `[X] [Y]`.
///
/// `o` when `zX·oY` (declared) or `oX·zY` (use ``VerifiedO``); `n` when `nX` (declared) or `zX·nY` (use ``VerifiedN``).
public struct AndV<X: ExpV, Y: ExpBKV>: ExpBKV where Y.Context == X.Context {
    public typealias Context = X.Context

    /// Creates `and_v(x,y)`.
    public init(_ x: X, _ y: Y) {
        self.x = x
        self.y = y
    }
    let x: X, y: Y

    public var compiled: [Script.Operation] {
        x.compiled + y.compiled
    }

    public var description: String {
        "and_v(\(x),\(y))"
    }

    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .andV(x.properties, y.properties) }
    }
}

extension AndV: ExpB where Y: ExpB {}
extension AndV: ExpK where Y: ExpK {}
extension AndV: ExpV where Y: ExpV {}

extension AndV: ModZ where X: ModZ, Y: ModZ {}
extension AndV: ModO where X: ModZ, Y: ModO {}
extension AndV: ModN where X: ModN {}
extension AndV: ModU where Y: ModU {}

/// Semantics: `X and Y`; Miniscript: `and_b(X,Y)`; Bitcoin Script: `[X] [Y] BOOLAND`.
///
/// `o` when `zX·oY` (declared) or `oX·zY` (use ``VerifiedO``); `n` when `nX` (declared) or `zX·nY` (use ``VerifiedN``).
public struct AndB<X: ExpB, Y: ExpW>: ExpB, ModU where Y.Context == X.Context {
    public typealias Context = X.Context

    /// Creates `and_b(x,y)`.
    public init(_ x: X, _ y: Y) {
        self.x = x
        self.y = y
    }
    let x: X, y: Y

    public var compiled: [Script.Operation] {
        x.compiled + y.compiled + [.boolAnd]
    }

    public var description: String {
        "and_b(\(x),\(y))"
    }

    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .andB(x.properties, y.properties) }
    }
}

extension AndB: ModZ where X: ModZ, Y: ModZ {}
extension AndB: ModO where X: ModZ, Y: ModO {}
extension AndB: ModN where X: ModN {}
extension AndB: ModD where X: ModD, Y: ModD {}

/// Semantics: `X and Y`; Miniscript: `and_n(X,Y) = andor(X,Y,0)`; Bitcoin Script: `[X] NOTIF 0 ELSE [Y] ENDIF`.
public struct AndN<X: ExpB & ModD & ModU, Y: ExpB>: ExpB, ModD where Y.Context == X.Context {
    public typealias Context = X.Context

    /// Creates `and_n(x,y)`.
    public init(_ x: X, _ y: Y) {
        self.x = x
        self.y = y
    }
    let x: X, y: Y
    public var compiled: [Script.Operation] { AndOr(x, y, Zero<Context>()).compiled }

    public var description: String {
        "and_n(\(x),\(y))"
    }

    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .andN(x.properties, y.properties) }
    }
}

// As `andor(X,Y,0)`: `0` is `zud` but never `o`.
extension AndN: ModZ where X: ModZ, Y: ModZ {}
extension AndN: ModO where X: ModO, Y: ModZ {}
extension AndN: ModU where Y: ModU {}

/// Semantics: `X or Z`; Miniscript: `or_b(X,Z)`; BitcoinScript: `[X] [Z] BOOLOR`.
///
/// `o` when `zX·oZ` (declared) or `oX·zZ` (use ``VerifiedO``).
public struct OrB<X: ExpB & ModD, Z: ExpW & ModD>: ExpB, ModD, ModU where Z.Context == X.Context {
    public typealias Context = X.Context

    /// Creates `or_b(x,z)`.
    public init(_ x: X, _ z: Z) {
        self.x = x
        self.z = z
    }
    let x: X, z: Z

    public var compiled: [Script.Operation] {
        x.compiled + z.compiled + [.boolOr]
    }

    public var description: String {
        "or_b(\(x),\(z))"
    }

    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .orB(x.properties, z.properties) }
    }
}

extension OrB: ModZ where X: ModZ, Z: ModZ {}
extension OrB: ModO where X: ModZ, Z: ModO {}

/// Semantics: `X or Z`; Miniscript: `or_c(X,Z)`; BitcoinScript: `[X] NOTIF [Z] ENDIF`.
public struct OrC<X: ExpB & ModD & ModU, Z: ExpV>: ExpV where Z.Context == X.Context {
    public typealias Context = X.Context

    /// Creates `or_c(x,z)`.
    public init(_ x: X, _ z: Z) {
        self.x = x
        self.z = z
    }
    let x: X, z: Z

    public var compiled: [Script.Operation] {
        x.compiled + [.notIf] + z.compiled + [.endIf]
    }

    public var description: String {
        "or_c(\(x),\(z))"
    }

    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .orC(x.properties, z.properties) }
    }
}

extension OrC: ModZ where X: ModZ, Z: ModZ {}
extension OrC: ModO where X: ModO, Z: ModZ {}

/// Semantics: `X or Z`; Miniscript: `or_d(X,Z)`; BitcoinScript: `[X] IFDUP NOTIF [Z] ENDIF`.
public struct OrD<X: ExpB & ModD & ModU, Z: ExpB>: ExpB where Z.Context == X.Context {
    public typealias Context = X.Context

    /// Creates `or_d(x,z)`.
    public init(_ x: X, _ z: Z) {
        self.x = x
        self.z = z
    }
    let x: X, z: Z

    public var compiled: [Script.Operation] {
        x.compiled + [.ifDup, .notIf] + z.compiled + [.endIf]
    }

    public var description: String {
        "or_d(\(x),\(z))"
    }

    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .orD(x.properties, z.properties) }
    }
}

extension OrD: ModZ where X: ModZ, Z: ModZ {}
extension OrD: ModO where X: ModO, Z: ModZ {}
extension OrD: ModD where Z: ModD {}
extension OrD: ModU where Z: ModU {}

/// Semantics: `X or Z`; Miniscript: `or_i(X,Z)`; BitcoinScript: `IF [X] ELSE [Z] ENDIF`.
///
/// `d` when `dX` (declared) or `dZ` (use ``VerifiedD``).
public struct OrI<X: ExpBKV, Z: ExpBKV>: ExpBKV where Z.Context == X.Context {
    public typealias Context = X.Context

    private init(x: X, z: Z) {
        self.x = x
        self.z = z
    }

    let x: X, z: Z

    public var compiled: [Script.Operation] {
        [.if] + x.compiled + [.else] + z.compiled + [.endIf]
    }

    public var description: String {
        "or_i(\(x),\(z))"
    }

    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .orI(x.properties, z.properties) }
    }
}

extension OrI: ExpB where X: ExpB, Z: ExpB {
    /// Creates `or_i(x,z)`.
    public init(_ x: X, _ z: Z) { self.init(x: x, z: z) }
}

extension OrI: ExpK where X: ExpK, Z: ExpK {
    /// Creates `or_i(x,z)`.
    public init(_ x: X, _ z: Z) { self.init(x: x, z: z) }
}

extension OrI: ExpV where X: ExpV, Z: ExpV {
    /// Creates `or_i(x,z)`.
    public init(_ x: X, _ z: Z) { self.init(x: x, z: z) }
}

extension OrI: ModO where X: ModZ, Z: ModZ {}
extension OrI: ModU where X: ModU, Z: ModU {}
extension OrI: ModD where X: ModD {}

/// Semantics: `X1 + ... + Xn = k`; Miniscript: `thresh(k,X1,...,Xn)`; BitcoinScript: `[X1] [X2] ADD ... [Xn] ADD ... <k> EQUAL`.
///
/// `o` when all subexpressions but one are `z` and that one is `o` (use ``VerifiedO``).
///
/// Build it like Miniscript, with `Thresh(k, x1, …)` for up to 20 subexpressions, or with a ``ThreshBuilder`` block
/// for any number, including subexpressions produced by a `for` loop:
///
/// ```swift
/// let a = Thresh(2, PK(key1), S∶PK(key2), SLN∶Older(144))
/// let b = Thresh(2) {
///     PK(key1)
///     S∶PK(key2)
///     SLN∶Older(144)
/// }
/// let c = Thresh(3) {
///     PK(key1)
///     for key in moreKeys { S∶PK(key) }
/// }
/// ```
///
/// Either way, the first subexpression must be `Bdu`, the others `Wdu`, and all must share the script context, which
/// is checked at compile time.
public struct Thresh_<Context: ScriptContext, Subexpressions: ThreshSubexpressions>: ExpB, ModD, ModU
where Subexpressions.Context == Context {

    /// - Precondition: `1 ≤ k ≤ n`, where `n` is the number of subexpressions.
    public init(_ k: Int, _ subexpressions: Subexpressions) {
        self.k = k
        self.list = subexpressions
        precondition(k >= 1 && k <= self.subexpressions.count)
    }

    let k: Int
    let list: Subexpressions

    var subexpressions: [any MiniscriptExp] { list.subexpressions }

    public var compiled: [Script.Operation] {
        let subexpressions = subexpressions
        var ops = subexpressions[0].compiled
        for x in subexpressions.dropFirst() { ops += x.compiled + [.add] }
        return ops + [.encodeMinimally(k), .equal]
    }

    public var description: String {
        "thresh(\(k),\(subexpressions.map(\.description).joined(separator: ",")))"
    }

    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .thresh(k: k, subexpressions.map(\.properties)) }
    }
}

extension Thresh_: ModZ where Subexpressions: ThreshSubexpressionsZ {}

/// The Miniscript fragment `thresh(k,X1,...,Xn)`, with its subexpressions written as a block. See ``Thresh_``.
/// - Precondition: `1 ≤ k ≤ n`.
public func Thresh<Context, S: ThreshSubexpressions>(
    _ k: Int, @ThreshBuilder<Context> _ subexpressions: () -> S
) -> Thresh_<Context, S> {
    Thresh_(k, subexpressions())
}

/// Semantics: `check(key1) + ... + check(keyn) = k (P2WSH only)`; Miniscript: `multi(k,key1,...,keyn)`; BitcoinScript: `<k> <key1> ... <keyn> <n> CHECKMULTISIG`.
public struct Multi: ExpB, ModN, ModD, ModU {
    public typealias Context = P2WSH

    /// Maximum number of keys in `multi` (`CHECKMULTISIG` limit).
    public static let maxKeys = MiniscriptProperties.maxMultiKeys

    /// Creates `multi(k,keys…)`.
    ///
    /// - Precondition: `1 ≤ k ≤ n ≤` ``maxKeys``, where `n` is the number of keys.
    public init(_ k: Int, _ keys: PublicKey...) {
        precondition(keys.count >= 1 && keys.count <= Self.maxKeys)
        precondition(k >= 1)
        precondition(k <= keys.count)
        self.k = k
        self.keys = keys
    }

    let k: Int
    let keys: [PublicKey]

    public var compiled: [Script.Operation] {
        let keysPushBytes =
            keys
            .map {
                guard let keyData = $0.compressedData else { preconditionFailure() }
                return keyData
            }
            .map { Script.Operation.pushBytes($0) }
        return [.encodeMinimally(k)] + keysPushBytes + [.encodeMinimally(keys.count), .checkMultisig]
    }

    public var description: String {
        let keysHex = keys.map(\.compressedData!).map(\.hex).joined(separator: ",")
        return "multi(\(k),\(keysHex))"
    }

    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .multi(k: k, keyCount: keys.count, context: context) }
    }
}

/// Semantics: `check(key1) + ... + check(keyn) = k (Tapscript only)`; Miniscript: `multi_a(k,key1,...,keyn)`; BitcoinScript: `<key1> CHECKSIG <key2> CHECKSIGADD ... <keyn> CHECKSIGADD <k> NUMEQUAL`.
public struct MultiA: ExpB, ModD, ModU {
    public typealias Context = Tapscript

    /// Creates `multi_a(k,keys…)`.
    ///
    /// - Precondition: `1 ≤ k ≤ n ≤ 255`, where `n` is the number of keys.
    public init(_ k: Int, _ keys: PublicKey...) {
        precondition(keys.count >= 1 && keys.count <= UInt8.max)
        precondition(k >= 1)
        precondition(k <= keys.count)
        self.k = k
        self.keys = keys
    }

    let k: Int
    let keys: [PublicKey]

    public var compiled: [Script.Operation] {
        let keysPushBytes = keys.dropFirst()
            .map(\.xOnlyData)
            .flatMap {
                [Script.Operation.pushBytes(Array($0)), .checkSigAdd]
            }
        return [.pushBytes(Array(keys[0].xOnlyData)), .checkSig] + keysPushBytes + [.encodeMinimally(k), .numEqual]
    }

    public var description: String {
        let keysHex = keys.map(\.xOnlyData).map(\.hex).joined(separator: ",")
        return "multi_a(\(k),\(keysHex))"
    }

    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .multiA(k: k, keyCount: keys.count, context: context) }
    }
}
