import Crypto

import struct BitcoinBase.Script
import struct BitcoinCrypto.Hash160
import struct BitcoinCrypto.PublicKey
import typealias BitcoinCrypto.RIPEMD160
import typealias BitcoinCrypto.SHA256
import struct BitcoinCrypto.SHA256d

indirect enum ASTNode {
    case wrapper(String, ASTNode)
    case fragment(String, [ASTNode])
    case arg(String)

    init?(_ source: String) throws(ParseError) {
        var tokens = Token.tokenize(source)
        if tokens.isEmpty {
            return nil
        }
        self = try parseRecursive(&tokens)
        guard tokens.isEmpty else {
            throw .unrecognizedSymbolsAtEnd
        }
    }

    var desugared: Self {
        switch self {
        case .wrapper(let name, let x):
            switch name {
            case "t":
                .fragment("and_v", [x.desugared, .arg("1")])
            case "l":
                .fragment("or_i", [.arg("0"), x.desugared])
            case "u":
                .fragment("or_i", [x.desugared, .arg("0")])
            default:
                .wrapper(name, x.desugared)
            }
        case .fragment(let name, let args):
            switch name {
            // Sugar with the wrong argument count is left as is, and rejected by `properties`.
            case "pk" where args.count == 1:
                .wrapper("c", .fragment("pk_k", [args[0].desugared]))
            case "pkh" where args.count == 1:
                .wrapper("c", .fragment("pk_h", [args[0].desugared]))
            case "and_n" where args.count == 2:
                .fragment("andor", [args[0].desugared, args[1].desugared, .arg("0")])
            default:
                .fragment(name, args.map(\.desugared))
            }
        case .arg(_):
            self
        }
    }

    /// Type and properties, derived with the shared rules in ``MiniscriptProperties``. Call on a desugared tree.
    var properties: MiniscriptProperties {
        get throws(ParseError) {
            switch self {
            case .wrapper(let name, let x):
                return try .wrapper(name, x.properties)
            case .fragment(let name, let args):
                func count(_ n: Int) throws(ParseError) {
                    guard args.count == n else { throw .wrongArgumentCount(fragment: name) }
                }
                func sub(_ i: Int) throws(ParseError) -> MiniscriptProperties { try args[i].properties }
                func number(_ i: Int) throws(ParseError) -> Int {
                    guard case .arg(let val) = args[i], let n = Int(val) else { throw .invalidArgumentValue }
                    return n
                }
                switch name {
                case "pk_k":
                    try count(1)
                    return .pkK
                case "pk_h":
                    try count(1)
                    return .pkH
                case "sha256", "ripemd160", "hash256", "hash160":
                    try count(1)
                    return .hash
                case "older":
                    try count(1)
                    return try .older(number(0))
                case "after":
                    try count(1)
                    return try .after(number(0))
                case "andor":
                    try count(3)
                    return try .andOr(sub(0), sub(1), sub(2))
                case "and_v", "and_b", "or_b", "or_c", "or_d", "or_i":
                    try count(2)
                    let (x, y) = (try sub(0), try sub(1))
                    return switch name {
                    case "and_v": try .andV(x, y)
                    case "and_b": try .andB(x, y)
                    case "or_b": try .orB(x, y)
                    case "or_c": try .orC(x, y)
                    case "or_d": try .orD(x, y)
                    default: try .orI(x, y)
                    }
                case "thresh":
                    guard args.count >= 2 else { throw .invalidArgumentValue }
                    let k = try number(0)
                    let subs = try args.dropFirst().map { arg throws(ParseError) in try arg.properties }
                    return try .thresh(k: k, subs)
                case "multi", "multi_a":
                    guard args.count >= 2 else { throw .invalidArgumentValue }
                    let k = try number(0)
                    return name == "multi"
                        ? try .multi(k: k, keyCount: args.count - 1) : try .multiA(k: k, keyCount: args.count - 1)
                case "pk", "pkh", "and_n":
                    // Only reached when desugaring skipped them because of a wrong argument count.
                    throw .wrongArgumentCount(fragment: name)
                default:
                    throw .unrecognizedFragment(name)
                }
            case .arg(let value):
                return switch value {
                case "0": .zero
                case "1": .one
                default: .constant
                }
            }
        }
    }

    var evaluated: [Script.Operation] {
        get throws(ParseError) {
            switch self {
            case .wrapper(let name, let x):
                var x = try x.evaluated
                switch name {
                case "a": return [.toAltStack] + x + [.fromAltStack]
                case "s": return [.swap] + x
                case "c": return x + [.checkSig]
                case "d": return [.dup, .if] + x + [.endIf]
                case "v":
                    guard let lastOp = x.popLast() else {
                        throw .invalidWrapperArgument
                    }
                    return switch lastOp {
                    case .checkSig: x + [.checkSigVerify]
                    case .checkMultisig: x + [.checkMultisigVerify]
                    case .equal: x + [.equalVerify]
                    case .numEqual: x + [.numEqualVerify]
                    default: x + [lastOp, .verify]
                    }
                case "j": return [.size, .zeroNotEqual, .if] + x + [.endIf]
                case "n": return x + [.zeroNotEqual]
                default: throw .unrecognizedWrapper(name)
                }
            case .fragment(let name, let args):
                switch name {
                case "pk_k":
                    guard case .arg(let val) = args[0], let data = [UInt8](hex: val),
                        let key = PublicKey(compressed: data)
                    else {
                        throw .invalidArgumentValue
                    }
                    return [.pushBytes(key.compressedData!)]
                case "pk_h":
                    guard case .arg(let val) = args[0], let data = [UInt8](hex: val),
                        let key = PublicKey(compressed: data)
                    else {
                        throw .invalidArgumentValue
                    }

                    // TODO-079: Use x-only key data for tapscript keys
                    let hash = [UInt8](BitcoinCrypto::Hash160.hash(data: key.compressedData!))
                    return [.dup, .hash160, .pushBytes(hash), .equalVerify]
                case "older":
                    guard case .arg(let val) = args[0], let n = Int(val) else {
                        throw .invalidArgumentValue
                    }
                    return [.encodeMinimally(n), .checkSequenceVerify]
                case "after":
                    guard case .arg(let val) = args[0], let n = Int(val) else {
                        throw .invalidArgumentValue
                    }
                    return [.encodeMinimally(n), .checkLocktimeVerify]
                case "sha256":
                    guard case .arg(let v) = args[0], let h = [UInt8](hex: v),
                        h.count == BitcoinCrypto::SHA256.Digest.byteCount
                    else {
                        throw .invalidArgumentValue
                    }
                    return [.size, .encodeMinimally(0x20), .equalVerify, .sha256, .pushBytes(h), .equal]
                case "ripemd160":
                    guard case .arg(let v) = args[0], let h = [UInt8](hex: v),
                        h.count == BitcoinCrypto::RIPEMD160.Digest.byteCount
                    else {
                        throw .invalidArgumentValue
                    }
                    return [.size, .encodeMinimally(0x20), .equalVerify, .ripemd160, .pushBytes(h), .equal]
                case "hash256":
                    guard case .arg(let v) = args[0], let h = [UInt8](hex: v),
                        h.count == BitcoinCrypto::SHA256d.Digest.byteCount
                    else {
                        throw .invalidArgumentValue
                    }
                    return [.size, .encodeMinimally(0x20), .equalVerify, .hash256, .pushBytes(h), .equal]
                case "hash160":
                    guard case .arg(let v) = args[0], let h = [UInt8](hex: v),
                        h.count == BitcoinCrypto::Hash160.Digest.byteCount
                    else {
                        throw .invalidArgumentValue
                    }
                    return [.size, .encodeMinimally(0x20), .equalVerify, .hash160, .pushBytes(h), .equal]
                case "andor":
                    let x = args[0]
                    let y = args[1]
                    let z = args[2]
                    return (try x.evaluated) + [.notIf] + (try z.evaluated) + [.else] + (try y.evaluated) + [.endIf]
                case "and_v":
                    let x = args[0]
                    let y = args[1]
                    return (try x.evaluated) + (try y.evaluated)
                case "and_b":
                    let x = args[0]
                    let y = args[1]
                    return (try x.evaluated) + (try y.evaluated) + [.boolAnd]
                case "or_b":
                    let x = args[0]
                    let z = args[1]
                    return (try x.evaluated) + (try z.evaluated) + [.boolOr]
                case "or_c":
                    let x = args[0]
                    let z = args[1]
                    return (try x.evaluated) + [.notIf] + (try z.evaluated) + [.endIf]
                case "or_d":
                    let x = args[0]
                    let z = args[1]
                    return (try x.evaluated) + [.ifDup, .notIf] + (try z.evaluated) + [.endIf]
                case "or_i":
                    let x = args[0]
                    let z = args[1]
                    return [.if] + (try x.evaluated) + [.else] + (try z.evaluated) + [.endIf]
                case "thresh":
                    guard case .arg(let val) = args[0], let k = Int(val), k >= 1, k <= args.count - 1 else {
                        throw .invalidArgumentValue
                    }
                    let x0 = args[1]
                    var extraOps = [Script.Operation]()
                    for xi in args.dropFirst(2) {
                        extraOps += (try xi.evaluated) + [.add]
                    }
                    return (try x0.evaluated) + extraOps + [.encodeMinimally(k), .equal]
                case "multi":
                    guard case .arg(let val) = args[0], let k = Int(val) else {
                        throw .invalidArgumentValue
                    }
                    let n = args.count - 1
                    let keysPushBytes = try args.dropFirst().map { arg throws(ParseError) in
                        guard case .arg(let val) = arg, let data = [UInt8](hex: val),
                            let key = PublicKey(compressed: data), let keyData = key.compressedData
                        else { throw .invalidArgumentValue }
                        return keyData
                    }.map { Script.Operation.pushBytes($0) }
                    return [.encodeMinimally(k)] + keysPushBytes + [.encodeMinimally(n), .checkMultisig]
                case "multi_a":
                    guard case .arg(let val) = args[0], let k = Int(val) else {
                        throw .invalidArgumentValue
                    }
                    let keys = try args.dropFirst().map { arg throws(ParseError) in
                        guard case .arg(let val) = arg, let data = [UInt8](hex: val), let key = PublicKey(xOnly: data)
                        else { throw .invalidArgumentValue }
                        return key
                    }
                    let keysPushBytes = keys.dropFirst().map(\.xOnlyData).flatMap {
                        [Script.Operation.pushBytes(Array($0)), .checkSigAdd]
                    }
                    return [.pushBytes(Array(keys[0].xOnlyData)), .checkSig] + keysPushBytes + [.encodeMinimally(k), .numEqual]
                default: throw .unrecognizedFragment(name)
                }
            case .arg(let value):
                guard let n = Int(value), n == 0 || n == 1 else {
                    throw .invalidFragmentArgumentType
                }
                return [.encodeMinimally(n)]
            }
        }
    }
}

extension ASTNode: CustomStringConvertible {
    var description: String {
        switch self {
        case .wrapper(let name, let arg):
            if case .wrapper(_, _) = arg {
                "\(name)\(arg.description)"
            } else {
                "\(name):\(arg.description)"
            }
        case .fragment(let name, let args):
            "\(name)(\(args.map(\.description).joined(separator: ",")))"
        case .arg(let value):
            value.description
        }
    }
}

private func parseRecursive(_ tokens: inout [Token]) throws(ParseError) -> ASTNode {
    let token = tokens.removeFirst()
    switch token {
    case .argument(let value):
        return .arg(value)
    case .wrapper(let name):
        guard var next = tokens.first else {
            throw .missingWrapperArgument
        }
        if case .colon = next {
            tokens.removeFirst()
            guard let nextNext = tokens.first else {
                throw .missingWrapperArgument
            }
            next = nextNext
        }
        switch next {
        // `0` and `1` are expressions too, e.g. `v:1` or `a:0`.
        case .wrapper(_), .fragment(_), .argument("0"), .argument("1"): break
        default: throw .invalidWrapperArgument
        }
        return .wrapper(name, try parseRecursive(&tokens))
    case .fragment(let name):
        guard let next = tokens.first, case .parenOpen = next else {
            throw .missingFragmentArguments
        }
        tokens.removeFirst()
        guard let nextNext = tokens.first else {
            throw .missingFragmentArguments
        }
        switch nextNext {
        case .argument(_), .wrapper(_), .fragment(_): break
        default: throw .invalidFragmentArgument
        }
        var more = true
        var args = [ASTNode]()
        while more {
            args.append(try parseRecursive(&tokens))
            guard let next = tokens.first else {
                throw .invalidFragmentArguments
            }
            switch next {
            case .parenClose:
                tokens.removeFirst()
                more = false
            case .comma:
                tokens.removeFirst()
                // If we got a comma, next must be a legit arg
                guard let nextNext = tokens.first else {
                    throw .missingFragmentArguments
                }
                switch nextNext {
                case .argument(_), .wrapper(_), .fragment(_): break
                default: throw .invalidFragmentArgument
                }
            default:
                // Not ",", not ")"
                throw .invalidFragmentArguments
            }
        }
        return .fragment(name, args)
    default:
        throw .unrecognizedSymbol
    }
}
