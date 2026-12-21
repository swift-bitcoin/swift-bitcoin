import Crypto
import struct BitcoinBase.Script
import struct BitcoinCrypto.Hash160
import struct BitcoinCrypto.PublicKey
import typealias BitcoinCrypto.RIPEMD160
import typealias BitcoinCrypto.SHA256
import struct BitcoinCrypto.SHA256d

import BitcoinMiniscriptCore

/// Compiling to script operations, which needs the Bitcoin modules and so lives outside `BitcoinMiniscriptCore`.
extension ASTNode {
    func evaluated(in context: Miniscript.Context) throws(ParseError) -> [Script.Operation] {
        switch self {
        case .wrapper(let name, let x):
            var x = try x.evaluated(in: context)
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
                guard case .arg(let val) = args[0], let data = [UInt8](hex: val), let key = context.key(data) else {
                    throw .invalidArgumentValue
                }
                return [.pushBytes(context.keyData(key))]
            case "pk_h":
                guard case .arg(let val) = args[0], let data = [UInt8](hex: val), let key = context.key(data) else {
                    throw .invalidArgumentValue
                }
                let hash = [UInt8](BitcoinCrypto::Hash160.hash(data: context.keyData(key)))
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
                return (try x.evaluated(in: context)) + [.notIf] + (try z.evaluated(in: context)) + [.else] + (try y.evaluated(in: context)) + [.endIf]
            case "and_v":
                let x = args[0]
                let y = args[1]
                return (try x.evaluated(in: context)) + (try y.evaluated(in: context))
            case "and_b":
                let x = args[0]
                let y = args[1]
                return (try x.evaluated(in: context)) + (try y.evaluated(in: context)) + [.boolAnd]
            case "or_b":
                let x = args[0]
                let z = args[1]
                return (try x.evaluated(in: context)) + (try z.evaluated(in: context)) + [.boolOr]
            case "or_c":
                let x = args[0]
                let z = args[1]
                return (try x.evaluated(in: context)) + [.notIf] + (try z.evaluated(in: context)) + [.endIf]
            case "or_d":
                let x = args[0]
                let z = args[1]
                return (try x.evaluated(in: context)) + [.ifDup, .notIf] + (try z.evaluated(in: context)) + [.endIf]
            case "or_i":
                let x = args[0]
                let z = args[1]
                return [.if] + (try x.evaluated(in: context)) + [.else] + (try z.evaluated(in: context)) + [.endIf]
            case "thresh":
                guard case .arg(let val) = args[0], let k = Int(val), k >= 1, k <= args.count - 1 else {
                    throw .invalidArgumentValue
                }
                let x0 = args[1]
                var extraOps = [Script.Operation]()
                for xi in args.dropFirst(2) {
                    extraOps += (try xi.evaluated(in: context)) + [.add]
                }
                return (try x0.evaluated(in: context)) + extraOps + [.encodeMinimally(k), .equal]
            case "multi":
                guard case .arg(let val) = args[0], let k = Int(val) else {
                    throw .invalidArgumentValue
                }
                let n = args.count - 1
                let keysPushBytes = try args.dropFirst().map { arg throws(ParseError) in
                    guard case .arg(let val) = arg, let data = [UInt8](hex: val), let key = context.key(data) else {
                        throw .invalidArgumentValue
                    }
                    return context.keyData(key)
                }.map { Script.Operation.pushBytes($0) }
                return [.encodeMinimally(k)] + keysPushBytes + [.encodeMinimally(n), .checkMultisig]
            case "multi_a":
                guard case .arg(let val) = args[0], let k = Int(val) else {
                    throw .invalidArgumentValue
                }
                let keys = try args.dropFirst().map { arg throws(ParseError) in
                    guard case .arg(let val) = arg, let data = [UInt8](hex: val), let key = context.key(data) else {
                        throw .invalidArgumentValue
                    }
                    return key
                }
                let keysPushBytes = keys.dropFirst().flatMap {
                    [Script.Operation.pushBytes(context.keyData($0)), .checkSigAdd]
                }
                return [.pushBytes(context.keyData(keys[0])), .checkSig] + keysPushBytes + [.encodeMinimally(k), .numEqual]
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
