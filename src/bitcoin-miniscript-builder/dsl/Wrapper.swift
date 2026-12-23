public import BitcoinMiniscript
public import struct BitcoinBase.Script

infix operator ∶ : AssignmentPrecedence

// MARK: - Identity A

public func ∶ <X: ExpB>(lhs: @escaping (_ x: X) -> A_<X>, rhs: X) -> A_<X> { lhs(rhs) }
public func A<X: ExpB>(_ x: X) -> A_<X> { A_(x) }

/// Semantics: `X (identities)`; Miniscript: `a:X`; BitcoinScript: `TOALTSTACK [X] FROMALTSTACK`.
public struct A_<X: ExpB>: ExpW {
    public typealias Context = X.Context

    public init(_ x: X) { self.x = x }
    let x: X

    public var compiled: [Script.Operation] {
        [.toAltStack] + x.compiled + [.fromAltStack]
    }

    public var description: String {
        "a:\(x)"
    }
}

extension A_: ModD where X: ModD {}
extension A_: ModU where X: ModU {}

// MARK: - Identity S

public func ∶ <X: ExpB & ModO>(lhs: @escaping (_ x: X) -> S_<X>, rhs: X) -> S_<X> { lhs(rhs) }
public func S<X: ExpB & ModO>(_ x: X) -> S_<X> { S_(x) }

/// Semantics: `X (identities)`; Miniscript: `s:X`; BitcoinScript: `SWAP [X]`.
public struct S_<X: ExpB & ModO>: ExpW {
    public typealias Context = X.Context

    public init(_ x: X) { self.x = x }
    let x: X

    public var compiled: [Script.Operation] {
        [.swap] + x.compiled
    }

    public var description: String {
        let xDescription = x.description
        if (try? /[astcdvjnlu]*\:/.prefixMatch(in: xDescription)) != nil {
            return "s\(xDescription)"
        } else {
            return "s:\(xDescription)"
        }
    }
}

extension S_: ModD where X: ModD {}
extension S_: ModU where X: ModU {}

// MARK: - Identity T

public func ∶ <X: ExpV>(lhs: @escaping (_ x: X) -> T_<X>, rhs: X) -> T_<X> { lhs(rhs) }
public func T<X: ExpV>(_ x: X) -> T_<X> { T_(x) }

/// Semantics: `X (identities)`; Miniscript: `t:X = and_v(X,1)`; BitcoinScript: `[X] 1`.
///
/// Like any `and_v`, `t:X` is never dissatisfiable.
public struct T_<X: ExpV>: ExpB, ModU {
    public typealias Context = X.Context

    public init(_ x: X) { self.x = x }
    let x: X
    public var compiled: [Script.Operation] { AndV(x, One<Context>()).compiled }

    public var description: String {
        let xDescription = x.description
        if (try? /[astcdvjnlu]*\:/.prefixMatch(in: xDescription)) != nil {
            return "t\(xDescription)"
        } else {
            return "t:\(xDescription)"
        }
    }
}

extension T_: ModZ where X: ModZ {}
extension T_: ModO where X: ModO {}
extension T_: ModN where X: ModN {}

// MARK: - Identity C

public func ∶ <X: ExpK>(lhs: @escaping (_ x: X) -> C_<X>, rhs: X) -> C_<X> { lhs(rhs) }
public func C<X: ExpK>(_ x: X) -> C_<X> { C_(x) }

/// Semantics: `C (identities)`; Miniscript: `c:X`; BitcoinScript: `[X] CHECKSIG`.
public struct C_<X: ExpK>: ExpB, ModU {
    public typealias Context = X.Context

    public init(_ x: X) { self.x = x }
    let x: X

    public var compiled: [Script.Operation] {
        x.compiled + [.checkSig]
    }

    public var description: String {
        let xDescription = x.description
        if (try? /[astcdvjnlu]*\:/.prefixMatch(in: xDescription)) != nil {
            return "c\(xDescription)"
        } else {
            return "c:\(xDescription)"
        }
    }
}

extension C_: ModO where X: ModO {}
extension C_: ModN where X: ModN {}
extension C_: ModD where X: ModD {}

// MARK: - Identity D

public func ∶ <X: ExpV & ModZ>(lhs: @escaping (_ x: X) -> D_<X>, rhs: X) -> D_<X> { lhs(rhs) }
public func D<X: ExpV & ModZ>(_ x: X) -> D_<X> { D_(x) }

/// Semantics: `X (identities)`; Miniscript: `d:X`; BitcoinScript: `DUP IF [X] ENDIF`.
///
/// `d:X` has the `u` property only in Tapscript, where `IF` requires its argument to be exactly empty or 1.
public struct D_<X: ExpV & ModZ>: ExpB, ModO, ModN, ModD {
    public typealias Context = X.Context


    public init(_ x: X) { self.x = x }
    let x: X

    public var compiled: [Script.Operation] {
        [.dup, .if] + x.compiled + [.endIf]
    }

    public var description: String {
        let xDescription = x.description
        if (try? /[astcdvjnlu]*\:/.prefixMatch(in: xDescription)) != nil {
            return "d\(xDescription)"
        } else {
            return "d:\(xDescription)"
        }
    }
}

extension D_: ModU where X.Context == Tapscript {}

// MARK: - Identity V

public func ∶ <X: ExpB>(lhs: @escaping (_ x: X) -> V_<X>, rhs: X) -> V_<X> { lhs(rhs) }
public func V<X: ExpB>(_ x: X) -> V_<X> { V_(x) }

/// Semantics: `X (identities)`; Miniscript: `v:X`; BitcoinScript: `[X] VERIFY (or VERIFY version of last opcode in [X])`.
public struct V_<X: ExpB>: ExpV {
    public typealias Context = X.Context

    public init(_ x: X) { self.x = x }
    let x: X

    public var compiled: [Script.Operation] {
        var xCompiled = x.compiled
        if let lastOp = xCompiled.popLast() {
            switch lastOp {
            case .checkSig:
                return xCompiled + [.checkSigVerify]
            case .checkMultisig:
                return xCompiled + [.checkMultisigVerify]
            case .equal:
                return xCompiled + [.equalVerify]
            case .numEqual:
                return xCompiled + [.numEqualVerify]
            default:
                return xCompiled + [lastOp, .verify]
            }
        } else {
            return [.verify]
        }
    }

    public var description: String {
        let xDescription = x.description
        if (try? /[astcdvjnlu]*\:/.prefixMatch(in: xDescription)) != nil {
            return "v\(xDescription)"
        } else {
            return "v:\(xDescription)"
        }
    }
}

extension V_: ModZ where X: ModZ {}
extension V_: ModO where X: ModO {}
extension V_: ModN where X: ModN {}

// MARK: - Identity J

public func ∶ <X: ExpB & ModN>(lhs: @escaping (_ x: X) -> J_<X>, rhs: X) -> J_<X> { lhs(rhs) }
public func J<X: ExpB & ModN>(_ x: X) -> J_<X> { J_(x) }

/// Semantics: `X (identities)`; Miniscript: `j:X`; BitcoinScript: `SIZE 0NOTEQUAL IF [X] ENDIF`.
public struct J_<X: ExpB & ModN>: ExpB, ModN, ModD {
    public typealias Context = X.Context

    public init(_ x: X) { self.x = x }
    let x: X

    public var compiled: [Script.Operation] {
        [.size, .zeroNotEqual, .if] + x.compiled + [.endIf]
    }

    public var description: String {
        let xDescription = x.description
        if (try? /[astcdvjnlu]*\:/.prefixMatch(in: xDescription)) != nil {
            return "j\(xDescription)"
        } else {
            return "j:\(xDescription)"
        }
    }
}

extension J_: ModO where X: ModO {}
extension J_: ModU where X: ModU {}

// MARK: - Identity N

public func ∶ <X: ExpB>(lhs: @escaping (_ x: X) -> N_<X>, rhs: X) -> N_<X> { lhs(rhs) }
public func N<X: ExpB>(_ x: X) -> N_<X> { N_(x) }

/// Semantics: `X (identities)`; Miniscript: `n:X`; BitcoinScript: `[X] 0NOTEQUAL`.
public struct N_<X: ExpB>: ExpB, ModU {
    public typealias Context = X.Context

    public init(_ x: X) { self.x = x }
    let x: X

    public var compiled: [Script.Operation] {
        x.compiled + [.zeroNotEqual]
    }

    public var description: String {
        let xDescription = x.description
        if (try? /[astcdvjnlu]*\:/.prefixMatch(in: xDescription)) != nil {
            return "n\(xDescription)"
        } else {
            return "n:\(xDescription)"
        }
    }
}

extension N_: ModZ where X: ModZ {}
extension N_: ModO where X: ModO {}
extension N_: ModN where X: ModN {}
extension N_: ModD where X: ModD {}

// MARK: - Identity L

public func ∶ <X: ExpB>(lhs: @escaping (_ x: X) -> L_<X>, rhs: X) -> L_<X> { lhs(rhs) }
public func L<X: ExpB>(_ x: X) -> L_<X> { L_(x) }

/// Semantics: `X (identities)`; Miniscript: `l:X = or_i(0,X)`; BitcoinScript: `IF 0 ELSE [X] ENDIF`.
public struct L_<X: ExpB>: ExpB, ModD {
    public typealias Context = X.Context

    public init(_ x: X) { self.x = x }
    let x: X
    public var compiled: [Script.Operation] { OrI(Zero<Context>(), x).compiled }

    public var description: String {
        let xDescription = x.description
        if (try? /[astcdvjnlu]*\:/.prefixMatch(in: xDescription)) != nil {
            return "l\(xDescription)"
        } else {
            return "l:\(xDescription)"
        }
    }
}

extension L_: ModO where X: ModZ {}
extension L_: ModU where X: ModU {}

// MARK: - Identity U

public func ∶ <X: ExpB>(lhs: @escaping (_ x: X) -> U_<X>, rhs: X) -> U_<X> { lhs(rhs) }
public func U<X: ExpB>(_ x: X) -> U_<X> { U_(x) }

/// Semantics: `X (identities)`; Miniscript: `u:X = or_i(X,0)`; BitcoinScript: `IF [X] ELSE 0 ENDIF`.
public struct U_<X: ExpB>: ExpB, ModD {
    public typealias Context = X.Context

    public init(_ x: X) { self.x = x }
    let x: X
    public var compiled: [Script.Operation] { OrI(x, Zero<Context>()).compiled }

    public var description: String {
        let xDescription = x.description
        if (try? /[astcdvjnlu]*\:/.prefixMatch(in: xDescription)) != nil {
            return "u\(xDescription)"
        } else {
            return "u:\(xDescription)"
        }
    }
}

extension U_: ModO where X: ModZ {}
extension U_: ModU where X: ModU {}

extension A_ {
    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .wrapper("a", x.properties, context: context) }
    }
}

extension S_ {
    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .wrapper("s", x.properties, context: context) }
    }
}

extension C_ {
    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .wrapper("c", x.properties, context: context) }
    }
}

extension T_ {
    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .wrapper("t", x.properties, context: context) }
    }
}

extension D_ {
    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .wrapper("d", x.properties, context: context) }
    }
}

extension V_ {
    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .wrapper("v", x.properties, context: context) }
    }
}

extension J_ {
    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .wrapper("j", x.properties, context: context) }
    }
}

extension N_ {
    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .wrapper("n", x.properties, context: context) }
    }
}

extension L_ {
    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .wrapper("l", x.properties, context: context) }
    }
}

extension U_ {
    public var properties: MiniscriptProperties {
        derive { () throws(ParseError) in try .wrapper("u", x.properties, context: context) }
    }
}
