import BitcoinMiniscriptCore
import Crypto

import struct BitcoinBase.Script
import struct BitcoinCrypto.Hash160
import struct BitcoinCrypto.PublicKey
import typealias BitcoinCrypto.RIPEMD160
import typealias BitcoinCrypto.SHA256
import struct BitcoinCrypto.SHA256d

/// Compiling to script operations, which needs the Bitcoin modules and so lives outside `BitcoinMiniscriptCore`.
extension ASTNode {
    /// A step of compilation: compile a node, or append operations around the code of its subexpressions.
    private enum Step {
        case compile(ASTNode)
        case emit([Script.Operation])
        /// Turns the last operation into its `VERIFY` form, or appends `VERIFY` (the `v:` wrapper).
        case verify
    }

    /// Compiles a desugared, type-checked expression. Iterative, so any depth compiles in constant stack space and in
    /// time linear in the size of the script.
    func compiled(in context: Miniscript.Context) throws(ParseError) -> [Script.Operation] {
        var ops = [Script.Operation]()
        var steps = [Step.compile(self)]
        while let step = steps.popLast() {
            switch step {
            case .emit(let more):
                ops += more
            case .verify:
                guard let lastOp = ops.popLast() else { throw .invalidWrapperArgument }
                switch lastOp {
                case .checkSig: ops.append(.checkSigVerify)
                case .checkMultisig: ops.append(.checkMultisigVerify)
                case .equal: ops.append(.equalVerify)
                case .numEqual: ops.append(.numEqualVerify)
                default: ops += [lastOp, .verify]
                }
            case .compile(let node):
                // Steps run last-pushed first, so push them in reverse.
                for step in try node.steps(in: context).reversed() { steps.append(step) }
            }
        }
        return ops
    }

    /// The steps that compile this node: its own operations around its subexpressions.
    private func steps(in context: Miniscript.Context) throws(ParseError) -> [Step] {
        switch self {
        case .wrapper(let name, let x):
            let x = Step.compile(x)
            switch name {
            case "a": return [.emit([.toAltStack]), x, .emit([.fromAltStack])]
            case "s": return [.emit([.swap]), x]
            case "c": return [x, .emit([.checkSig])]
            case "d": return [.emit([.dup, .if]), x, .emit([.endIf])]
            case "v": return [x, .verify]
            case "j": return [.emit([.size, .zeroNotEqual, .if]), x, .emit([.endIf])]
            case "n": return [x, .emit([.zeroNotEqual])]
            default: throw .unrecognizedWrapper(name)
            }
        case .fragment(let name, let args):
            let subs = args.map(Step.compile)
            switch name {
            case "andor": return [subs[0], .emit([.notIf]), subs[2], .emit([.else]), subs[1], .emit([.endIf])]
            case "and_v": return [subs[0], subs[1]]
            case "and_b": return [subs[0], subs[1], .emit([.boolAnd])]
            case "or_b": return [subs[0], subs[1], .emit([.boolOr])]
            case "or_c": return [subs[0], .emit([.notIf]), subs[1], .emit([.endIf])]
            case "or_d": return [subs[0], .emit([.ifDup, .notIf]), subs[1], .emit([.endIf])]
            case "or_i": return [.emit([.if]), subs[0], .emit([.else]), subs[1], .emit([.endIf])]
            case "thresh":
                guard case .arg(let val) = args[0], let k = Int(val), k >= 1, k <= args.count - 1 else {
                    throw .invalidArgumentValue
                }
                var steps = [subs[1]]
                for sub in subs.dropFirst(2) { steps += [sub, .emit([.add])] }
                return steps + [.emit([.encodeMinimally(k), .equal])]
            default:
                return [.emit(try leaf(name, args, in: context))]
            }
        case .arg(let value):
            guard let n = Int(value), n == 0 || n == 1 else {
                throw .invalidFragmentArgumentType
            }
            return [.emit([.encodeMinimally(n)])]
        }
    }

    /// The operations of a fragment without subexpressions.
    private func leaf(_ name: String, _ args: [ASTNode], in context: Miniscript.Context) throws(ParseError)
        -> [Script.Operation]
    {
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
        case "expr_raw_pk_h":
            guard case .arg(let val) = args[0], let hash = [UInt8](hex: val), hash.count == 20 else {
                throw .invalidArgumentValue
            }
            return [.dup, .hash160, .pushBytes(hash), .equalVerify]
        case "older", "after":
            guard case .arg(let val) = args[0], let n = Int(val) else {
                throw .invalidArgumentValue
            }
            return [.encodeMinimally(n), name == "older" ? .checkSequenceVerify : .checkLocktimeVerify]
        case "sha256", "ripemd160", "hash256", "hash160":
            let (length, op): (Int, Script.Operation) =
                switch name {
                case "sha256": (BitcoinCrypto::SHA256.Digest.byteCount, .sha256)
                case "ripemd160": (BitcoinCrypto::RIPEMD160.Digest.byteCount, .ripemd160)
                case "hash256": (BitcoinCrypto::SHA256d.Digest.byteCount, .hash256)
                default: (BitcoinCrypto::Hash160.Digest.byteCount, .hash160)
                }
            guard case .arg(let v) = args[0], let h = [UInt8](hex: v), h.count == length else {
                throw .invalidArgumentValue
            }
            return [.size, .encodeMinimally(0x20), .equalVerify, op, .pushBytes(h), .equal]
        case "multi", "multi_a":
            guard case .arg(let val) = args[0], let k = Int(val) else {
                throw .invalidArgumentValue
            }
            let keys = try args.dropFirst().map { arg throws(ParseError) in
                guard case .arg(let val) = arg, let data = [UInt8](hex: val), let key = context.key(data) else {
                    throw .invalidArgumentValue
                }
                return context.keyData(key)
            }
            if name == "multi" {
                return [.encodeMinimally(k)] + keys.map { .pushBytes($0) } + [
                    .encodeMinimally(keys.count), .checkMultisig,
                ]
            }
            let others = keys.dropFirst().flatMap { [Script.Operation.pushBytes($0), .checkSigAdd] }
            return [.pushBytes(keys[0]), .checkSig] + others + [.encodeMinimally(k), .numEqual]
        default:
            throw .unrecognizedFragment(name)
        }
    }
}
