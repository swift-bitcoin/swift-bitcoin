package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.ECDSASignature

extension Script {
    /// A script operation.
    public enum Operation: Equatable, Sendable {
        case zero
        case pushBytes([UInt8])
        case pushData1([UInt8])
        case pushData2([UInt8])
        case pushData4([UInt8])
        case oneNegate
        case success(UInt8)
        case constant(UInt8)
        case noOp, /* ver, */ `if`, notIf, verIf, verNotIf, `else`, endIf, verify, `return`, toAltStack, fromAltStack,
            twoDrop, twoDup, threeDup, twoOver, twoRot, twoSwap, ifDup, depth, drop, dup, nip, over, pick, roll, rot,
            swap, tuck, cat, subStr, left, right, size, invert, and, or, xor, equal, equalVerify, oneAdd, oneSub,
            twoMul, twoDiv, negate, abs, not, zeroNotEqual, add, sub, mul, div, mod, lShift, rShift, boolAnd, boolOr,
            numEqual, numEqualVerify, numNotEqual, lessThan, greaterThan, lessThanOrEqual, greaterThanOrEqual, min, max,
            within, ripemd160, sha1, sha256, hash160, hash256, codeSeparator, checkSig, checkSigVerify, checkMultisig,
            checkMultisigVerify, noOp1, checkLocktimeVerify, checkSequenceVerify, noOp4, noOp5, noOp6, noOp7, noOp8,
            noOp9, noOp10, checkSigAdd
        case unknown(UInt8)
        case pubKeyHash, pubKey, invalidOpCode
    }
}

extension Script.Operation {
    /// Sighash type annotations as rendered by Bitcoin Core's `ScriptToAsmStr()`.
    fileprivate static let sighashTypeAnnotations: [UInt8: String] = [
        0x01: "[ALL]", 0x81: "[ALL|ANYONECANPAY]",
        0x02: "[NONE]", 0x82: "[NONE|ANYONECANPAY]",
        0x03: "[SINGLE]", 0x83: "[SINGLE|ANYONECANPAY]",
    ]

    public var pushedData: [UInt8]? {
        switch self {
        case .zero: []
        case .oneNegate: try! ScriptNumber(-1).data
        case .constant(let k): ScriptNumber(k).data
        case .pushBytes(let d), .pushData1(let d), .pushData2(let d), .pushData4(let d): d
        default: nil
        }
    }

    public var isPush: Bool {
        switch self {
        case .zero, .oneNegate, .constant(_), .pushBytes(_), .pushData1(_), .pushData2(_), .pushData4(_): true
        default: false
        }
    }

    var isMinimalPush: Bool {
        switch self {
        case .pushBytes(let data):
            if data.count == 1 {
                if data.first! >= 1 && data.first! <= 16 {
                    return false
                }
                if data == ScriptNumber.negativeOne.data {
                    return false
                }
                return true
            }
            return true
        case .pushData1(let data):
            return data.count > 75
        case .pushData2(let data):
            return data.count > UInt8.max
        default:
            return true
        }
    }

    /// The opcode; meaningful only when ``isEncodable``.
    var opCode: UInt8 {
        switch self {
        case .zero: 0x00
        case .pushBytes(let d): UInt8(truncatingIfNeeded: d.count)
        case .pushData1(_): 0x4c
        case .pushData2(_): 0x4d
        case .pushData4(_): 0x4e
        case .oneNegate: 0x4f
        case .success(let k): k
        case .constant(let k): 0x50 &+ k
        case .noOp: 0x61
        case .if: 0x63
        case .notIf: 0x64
        case .verIf: 0x65
        case .verNotIf: 0x66
        case .else: 0x67
        case .endIf: 0x68
        case .verify: 0x69
        case .return: 0x6a
        case .toAltStack: 0x6b
        case .fromAltStack: 0x6c
        case .twoDrop: 0x6d
        case .twoDup: 0x6e
        case .threeDup: 0x6f
        case .twoOver: 0x70
        case .twoRot: 0x71
        case .twoSwap: 0x72
        case .ifDup: 0x73
        case .depth: 0x74
        case .drop: 0x75
        case .dup: 0x76
        case .nip: 0x77
        case .over: 0x78
        case .pick: 0x79
        case .roll: 0x7a
        case .rot: 0x7b
        case .swap: 0x7c
        case .tuck: 0x7d
        case .cat: 0x7e
        case .subStr: 0x7f
        case .left: 0x80
        case .right: 0x81
        case .size: 0x82
        case .invert: 0x83
        case .and: 0x84
        case .or: 0x85
        case .xor: 0x86
        case .equal: 0x87
        case .equalVerify: 0x88
        case .oneAdd: 0x8b
        case .oneSub: 0x8c
        case .twoMul: 0x8d
        case .twoDiv: 0x8e
        case .negate: 0x8f
        case .abs: 0x90
        case .not: 0x91
        case .zeroNotEqual: 0x92
        case .add: 0x93
        case .sub: 0x94
        case .mul: 0x95
        case .div: 0x96
        case .mod: 0x97
        case .lShift: 0x98
        case .rShift: 0x99
        case .boolAnd: 0x9a
        case .boolOr: 0x9b
        case .numEqual: 0x9c
        case .numEqualVerify: 0x9d
        case .numNotEqual: 0x9e
        case .lessThan: 0x9f
        case .greaterThan: 0xa0
        case .lessThanOrEqual: 0xa1
        case .greaterThanOrEqual: 0xa2
        case .min: 0xa3
        case .max: 0xa4
        case .within: 0xa5
        case .ripemd160: 0xa6
        case .sha1: 0xa7
        case .sha256: 0xa8
        case .hash160: 0xa9
        case .hash256: 0xaa
        case .codeSeparator: 0xab
        case .checkSig: 0xac
        case .checkSigVerify: 0xad
        case .checkMultisig: 0xae
        case .checkMultisigVerify: 0xaf
        case .noOp1: 0xb0
        case .checkLocktimeVerify: 0xb1
        case .checkSequenceVerify: 0xb2
        case .noOp4: 0xb3
        case .noOp5: 0xb4
        case .noOp6: 0xb5
        case .noOp7: 0xb6
        case .noOp8: 0xb7
        case .noOp9: 0xb8
        case .noOp10: 0xb9
        case .checkSigAdd: 0xba
        case .unknown(let k): k
        case .pubKeyHash: 0xfd
        case .pubKey: 0xfe
        case .invalidOpCode: 0xff
        }
    }

    func keyword(_ sigVersion: SigVersion = .witnessV1) -> String {
        switch self {
        case .zero: "OP_0"
        case .pushBytes(_): "OP_PUSHBYTES"
        case .pushData1(_): "OP_PUSHDATA1"
        case .pushData2(_): "OP_PUSHDATA2"
        case .pushData4(_): "OP_PUSHDATA4"
        case .oneNegate: "OP_1NEGATE"
        case .success(let k):
            if sigVersion == .base || sigVersion == .witnessV0 {
                if k == 80 {
                    "OP_RESERVED"
                } else if k == 137 {
                    "OP_RESERVED1"
                } else if k == 138 {
                    "OP_RESERVED2"
                } else if k == 98 {
                    "OP_VER"
                } else {
                    "OP_UNKNOWN"
                }
            } else {
                "OP_SUCCESS\(k)"
            }
        case .constant(let k): "OP_\(k)"
        case .noOp: "OP_NOP"
        case .if: "OP_IF"
        case .notIf: "OP_NOTIF"
        case .verIf: "OP_VERIF"
        case .verNotIf: "OP_VERNOTIF"
        case .else: "OP_ELSE"
        case .endIf: "OP_ENDIF"
        case .verify: "OP_VERIFY"
        case .return: "OP_RETURN"
        case .toAltStack: "OP_TOALTSTACK"
        case .fromAltStack: "OP_FROMALTSTACK"
        case .twoDrop: "OP_2DROP"
        case .twoDup: "OP_2DUP"
        case .threeDup: "OP_3DUP"
        case .twoOver: "OP_2OVER"
        case .twoRot: "OP_2ROT"
        case .twoSwap: "OP_2SWAP"
        case .ifDup: "OP_IFDUP"
        case .depth: "OP_DEPTH"
        case .drop: "OP_DROP"
        case .dup: "OP_DUP"
        case .nip: "OP_NIP"
        case .over: "OP_OVER"
        case .pick: "OP_PICK"
        case .roll: "OP_ROLL"
        case .rot: "OP_ROT"
        case .swap: "OP_SWAP"
        case .tuck: "OP_TUCK"
        case .cat: "OP_CAT"
        case .subStr: "OP_SUBSTR"
        case .left: "OP_LEFT"
        case .right: "OP_RIGHT"
        case .size: "OP_SIZE"
        case .invert: "OP_INVERT"
        case .and: "OP_AND"
        case .or: "OP_OR"
        case .xor: "OP_XOR"
        case .equal: "OP_EQUAL"
        case .equalVerify: "OP_EQUALVERIFY"
        case .oneAdd: "OP_1ADD"
        case .oneSub: "OP_1SUB"
        case .twoMul: "OP_2MUL"
        case .twoDiv: "OP_2DIV"
        case .negate: "OP_NEGATE"
        case .abs: "OP_ABS"
        case .not: "OP_NOT"
        case .zeroNotEqual: "OP_0NOTEQUAL"
        case .add: "OP_ADD"
        case .sub: "OP_SUB"
        case .mul: "OP_MUL"
        case .div: "OP_DIV"
        case .mod: "OP_MOD"
        case .lShift: "OP_LSHIFT"
        case .rShift: "OP_RSHIFT"
        case .boolAnd: "OP_BOOLAND"
        case .boolOr: "OP_BOOLOR"
        case .numEqual: "OP_NUMEQUAL"
        case .numEqualVerify: "OP_NUMEQUALVERIFY"
        case .numNotEqual: "OP_NUMNOTEQUAL"
        case .lessThan: "OP_LESSTHAN"
        case .greaterThan: "OP_GREATERTHAN"
        case .lessThanOrEqual: "OP_LESSTHANOREQUAL"
        case .greaterThanOrEqual: "OP_GREATERTHANOREQUAL"
        case .min: "OP_MIN"
        case .max: "OP_MAX"
        case .within: "OP_WITHIN"
        case .ripemd160: "OP_RIPEMD160"
        case .sha1: "OP_SHA1"
        case .sha256: "OP_SHA256"
        case .hash160: "OP_HASH160"
        case .hash256: "OP_HASH256"
        case .codeSeparator: "OP_CODESEPARATOR"
        case .checkSig: "OP_CHECKSIG"
        case .checkSigVerify: "OP_CHECKSIGVERIFY"
        case .checkMultisig: "OP_CHECKMULTISIG"
        case .checkMultisigVerify: "OP_CHECKMULTISIGVERIFY"
        case .noOp1: "OP_NOP1"
        case .checkLocktimeVerify: "OP_CHECKLOCKTIMEVERIFY"
        case .checkSequenceVerify: "OP_CHECKSEQUENCEVERIFY"
        case .noOp4: "OP_NOP4"
        case .noOp5: "OP_NOP5"
        case .noOp6: "OP_NOP6"
        case .noOp7: "OP_NOP7"
        case .noOp8: "OP_NOP8"
        case .noOp9: "OP_NOP9"
        case .noOp10: "OP_NOP10"
        case .checkSigAdd: "OP_CHECKSIGADD"
        case .unknown(_): "OP_UNKNOWN"
        case .pubKeyHash: "OP_PUBKEYHASH"
        case .pubKey: "OP_PUBKEY"
        case .invalidOpCode: "OP_INVALIDOPCODE"
        }
    }

    /// Whether the operation has an encoding: a push's data fits its opcode or length prefix, and a `success`,
    /// `constant` or `unknown` operation carries a value its opcode range allows.
    var isEncodable: Bool {
        switch self {
        case .pushBytes(let d): d.count > 0 && d.count <= 75
        case .pushData1(let d): d.count <= UInt8.max
        case .pushData2(let d): d.count <= UInt16.max
        case .pushData4(let d): d.count <= UInt32.max
        case .success(let k):
            k == 80 || k == 98 || (k >= 126 && k <= 129) || (k >= 131 && k <= 134) || (k >= 137 && k <= 138)
                || (k >= 141 && k <= 142) || (k >= 149 && k <= 153) || (k >= 187 && k <= 254)
        case .constant(let k): k > 0 && k < 17
        case .unknown(let k): k >= 0xbb && k <= 0xfc
        default: true
        }
    }

    /// The assembly representation of a single operation, analog to Bitcoin Core's `ScriptToAsmStr()`.
    ///
    /// Small data pushes are rendered as script numbers; larger ones as plain hex. Pass `attemptSighashDecode`
    /// for scripts which may contain signatures (i.e. scriptSigs) to annotate the sighash type of
    /// strictly-encoded signatures.
    func asm(_ sigVersion: SigVersion = .witnessV1, attemptSighashDecode: Bool = false) -> String {
        switch self {
        case .zero:
            return "0"
        case .oneNegate:
            return "-1"
        case .constant(let k):
            return "\(k)"
        case .pushBytes(let d), .pushData1(let d), .pushData2(let d), .pushData4(let d):
            if d.count <= 4, let number = try? ScriptNumber(d) {
                return "\(number.value)"
            }
            if attemptSighashDecode,
                let extendedSig = ECDSASignature.Extended(d, skipCheck: true),
                extendedSig.signature.isStrictDER,
                let annotation = Self.sighashTypeAnnotations[d.last!]
            {
                return Array(d.dropLast()).hex + annotation
            }
            return d.hex
        default:
            return keyword(sigVersion)
        }
    }

    public static func encodeMinimally(_ value: Int) -> Script.Operation {
        switch value {
        case -1:
            return .oneNegate
        case 0:
            return .zero
        case 1...16:
            return .constant(UInt8(value))
        default:
            return encodeMinimally(minimalNumberEncoding(value))
        }
    }

    /// Bitcoin Core's `CScriptNum::serialize`: the shortest little-endian sign-and-magnitude encoding of `value`,
    /// for any 64-bit value (script arithmetic is limited to smaller numbers, but pushes aren't).
    private static func minimalNumberEncoding(_ value: Int) -> [UInt8] {
        guard value != 0 else { return [] }
        var magnitude = value.magnitude
        var result = [UInt8]()
        while magnitude > 0 {
            result.append(UInt8(truncatingIfNeeded: magnitude))
            magnitude >>= 8
        }
        if result[result.count - 1] & 0x80 != 0 {
            result.append(value < 0 ? 0x80 : 0)
        } else if value < 0 {
            result[result.count - 1] |= 0x80
        }
        return result
    }

    public static func encodeMinimally(_ data: Span<UInt8>) -> Script.Operation {
        encodeMinimally([UInt8](data.bytes))
    }

    public static func encodeMinimally(_ data: [UInt8]) -> Script.Operation {
        switch data.count {
        case 0: .zero
        case 1:
            // TODO-026: Add coverage for script operation parsing
            if data == ScriptNumber.negativeOne.data {
                encodeMinimally(-1)
            } else if data[0] >= 1 && data[0] <= 16 {
                encodeMinimally(Int(data[0]))
            } else {
                .pushBytes(data)
            }
        case 2...75: .pushBytes(data)
        case 76...Int(UInt8.max): .pushData1(data)
        case (Int(UInt8.max) + 1)...Int(UInt16.max): .pushData2(data)
        case (Int(UInt16.max) + 1)...Int(UInt32.max): .pushData4(data)
        default: .invalidOpCode  // More data than any push can carry.
        }
    }
}

extension Script.Operation: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        // decoder.setCheckpoint()
        let range = input.parserRange

        let opCode = try UInt8(parsing: &input)
        switch opCode {
        // OP_ZERO
        case Self.zero.opCode: self = .zero

        // OP_PUSHBYTES, OP_PUSHDATA1, OP_PUSHDATA2, OP_PUSHDATA4
        case 0x01...0x4b:
            do {
                let payload = try [UInt8](parsing: &input, byteCount: Int(opCode))
                self = .pushBytes(payload)
            } catch {
                // decoder.revert()
                try input.seek(toRange: range)
                throw error
            }
        case 0x4c:
            do {
                let count = try UInt8(parsing: &input)
                let payload = try [UInt8](parsing: &input, byteCount: Int(count))
                self = .pushData1(payload)
            } catch {
                // decoder.revert()
                try input.seek(toRange: range)
                throw error
            }
        case 0x4d:
            do {
                let count = try UInt16(parsingLittleEndian: &input)
                let payload = try [UInt8](parsing: &input, byteCount: Int(count))
                self = .pushData2(payload)
            } catch {
                // decoder.revert()
                try input.seek(toRange: range)
                throw error
            }
        case 0x4e:
            do {
                let count = try UInt32(parsingLittleEndian: &input)
                let payload = try [UInt8](parsing: &input, byteCount: Int(count))
                self = .pushData4(payload)
            } catch {
                // decoder.revert()
                try input.seek(toRange: range)
                throw error
            }

        // If any opcode numbered 80, 98, 126-129, 131-134, 137-138, 141-142, 149-153, 187-254 is encountered, validation succeeds
        case Self.success(80).opCode,
            Self.success(98 /*0x62*/).opCode,
            Self.success(137).opCode...Self.success(138).opCode,
            Self.success(126).opCode...Self.success(129).opCode,
            Self.success(131).opCode...Self.success(134).opCode,
            Self.success(141).opCode...Self.success(142).opCode,
            Self.success(149).opCode...Self.success(153).opCode,
            Self.success(187).opCode...Self.success(254).opCode:
            self = .success(opCode)

        case Self.oneNegate.opCode: self = .oneNegate

        // Constants
        case Self.constant(1).opCode...Self.constant(16).opCode:
            self = .constant(opCode - 0x50)

        case Self.noOp.opCode: self = .noOp

        case Self.if.opCode: self = .if
        case Self.notIf.opCode: self = .notIf
        case Self.verIf.opCode: self = .verIf
        case Self.verNotIf.opCode: self = .verNotIf
        case Self.else.opCode: self = .else
        case Self.endIf.opCode: self = .endIf
        case Self.verify.opCode: self = .verify
        case Self.return.opCode: self = .return
        case Self.toAltStack.opCode: self = .toAltStack
        case Self.fromAltStack.opCode: self = .fromAltStack
        case Self.twoDrop.opCode: self = .twoDrop
        case Self.twoDup.opCode: self = .twoDup
        case Self.threeDup.opCode: self = .threeDup
        case Self.twoOver.opCode: self = .twoOver
        case Self.twoRot.opCode: self = .twoRot
        case Self.twoSwap.opCode: self = .twoSwap
        case Self.ifDup.opCode: self = .ifDup
        case Self.depth.opCode: self = .depth
        case Self.drop.opCode: self = .drop
        case Self.dup.opCode: self = .dup
        case Self.nip.opCode: self = .nip
        case Self.over.opCode: self = .over
        case Self.pick.opCode: self = .pick
        case Self.roll.opCode: self = .roll
        case Self.rot.opCode: self = .rot
        case Self.swap.opCode: self = .swap
        case Self.tuck.opCode: self = .tuck
        case Self.cat.opCode: self = .cat
        case Self.subStr.opCode: self = .subStr
        case Self.left.opCode: self = .left
        case Self.right.opCode: self = .right
        case Self.size.opCode: self = .size
        case Self.invert.opCode: self = .invert
        case Self.and.opCode: self = .and
        case Self.or.opCode: self = .or
        case Self.xor.opCode: self = .xor
        case Self.equal.opCode: self = .equal
        case Self.equalVerify.opCode: self = .equalVerify
        case Self.oneAdd.opCode: self = .oneAdd
        case Self.oneSub.opCode: self = .oneSub
        case Self.twoMul.opCode: self = .twoMul
        case Self.twoDiv.opCode: self = .twoDiv
        case Self.negate.opCode: self = .negate
        case Self.abs.opCode: self = .abs
        case Self.not.opCode: self = .not
        case Self.zeroNotEqual.opCode: self = .zeroNotEqual
        case Self.add.opCode: self = .add
        case Self.sub.opCode: self = .sub
        case Self.mul.opCode: self = .mul
        case Self.div.opCode: self = .div
        case Self.mod.opCode: self = .mod
        case Self.lShift.opCode: self = .lShift
        case Self.rShift.opCode: self = .rShift
        case Self.boolAnd.opCode: self = .boolAnd
        case Self.boolOr.opCode: self = .boolOr
        case Self.numEqual.opCode: self = .numEqual
        case Self.numEqualVerify.opCode: self = .numEqualVerify
        case Self.numNotEqual.opCode: self = .numNotEqual
        case Self.lessThan.opCode: self = .lessThan
        case Self.greaterThan.opCode: self = .greaterThan
        case Self.lessThanOrEqual.opCode: self = .lessThanOrEqual
        case Self.greaterThanOrEqual.opCode: self = .greaterThanOrEqual
        case Self.min.opCode: self = .min
        case Self.max.opCode: self = .max
        case Self.within.opCode: self = .within
        case Self.ripemd160.opCode: self = .ripemd160
        case Self.sha1.opCode: self = .sha1
        case Self.sha256.opCode: self = .sha256
        case Self.hash160.opCode: self = .hash160
        case Self.hash256.opCode: self = .hash256
        case Self.codeSeparator.opCode: self = .codeSeparator
        case Self.checkSig.opCode: self = .checkSig
        case Self.checkSigVerify.opCode: self = .checkSigVerify
        case Self.checkMultisig.opCode: self = .checkMultisig
        case Self.checkMultisigVerify.opCode: self = .checkMultisigVerify
        case Self.noOp1.opCode: self = .noOp1
        case Self.checkLocktimeVerify.opCode: self = .checkLocktimeVerify
        case Self.checkSequenceVerify.opCode: self = .checkSequenceVerify
        case Self.noOp4.opCode: self = .noOp4
        case Self.noOp5.opCode: self = .noOp5
        case Self.noOp6.opCode: self = .noOp6
        case Self.noOp7.opCode: self = .noOp7
        case Self.noOp8.opCode: self = .noOp8
        case Self.noOp9.opCode: self = .noOp9
        case Self.noOp10.opCode: self = .noOp10
        case Self.checkSigAdd.opCode: self = .checkSigAdd
        case Self.unknown(0xbb).opCode...Self.unknown(0xfc).opCode: self = .unknown(opCode)
        case Self.pubKeyHash.opCode: self = .pubKeyHash
        case Self.pubKey.opCode: self = .pubKey
        case Self.invalidOpCode.opCode: self = .invalidOpCode
        default: fatalError()
        }
        // decoder.clearCheckpoint()
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        guard isEncodable else {
            encodedForm.countBytes(into: &counter, format: format)
            return
        }
        counter.count(UInt8.self) // opCode
        switch self {
        case .pushData1(_):
            counter.count(UInt8.self)
        case .pushData2(_):
            counter.count(UInt16.self)
        case .pushData4(_):
            counter.count(UInt32.self)
        default: break
        }
        switch self {
        case .pushBytes(let d), .pushData1(let d), .pushData2(let d), .pushData4(let d):
            counter.countSize(d.count)
        default: break
        }
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        guard isEncodable else {
            try encodedForm.encode(into: &out, format: format)
            return
        }
        out.append(opCode)
        switch self {
        case .pushData1(let d):
            out.append(UInt8(d.count))
        case .pushData2(let d):
            out.append(UInt16(d.count).littleEndian, as: UInt16.self)
        case .pushData4(let d):
            out.append(UInt32(d.count).littleEndian, as: UInt32.self)
        default: break
        }
        switch self {
        case .pushBytes(let d), .pushData1(let d), .pushData2(let d), .pushData4(let d):
            out.append(contentsOf: d)
        default: break
        }
    }

    /// The operation written in place of one that has no encoding of its own (see ``isEncodable``).
    ///
    /// A push is written with the smallest opcode its data fits, as Bitcoin Core's `CScript` does, so it decodes as
    /// a different case. Any other operation is written as `OP_INVALIDOPCODE`, which fails the script when it runs,
    /// as the operation itself would.
    private var encodedForm: Script.Operation {
        switch self {
        case .pushBytes(let d), .pushData1(let d), .pushData2(let d), .pushData4(let d):
            switch d.count {
            case 0: .zero
            case 1...75: .pushBytes(d)
            case 76...Int(UInt8.max): .pushData1(d)
            case (Int(UInt8.max) + 1)...Int(UInt16.max): .pushData2(d)
            case (Int(UInt16.max) + 1)...Int(UInt32.max): .pushData4(d)
            default: .invalidOpCode
            }
        default: .invalidOpCode
        }
    }
}
