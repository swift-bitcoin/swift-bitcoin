package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter
package import struct BitcoinCrypto.ECDSASignature

extension Script {
    /// A script operation: an opcode with the data a push carries, or the value that identifies an opcode in a range.
    ///
    /// Numbers are little-endian, with the sign in the top bit of the last byte, and limited to 4 bytes as
    /// operands. True is any value but zero or negative zero.
    public enum Operation: Hashable, Sendable {
        /// `OP_0`: pushes an empty array, which is false and the number zero.
        case zero

        /// `OP_PUSHBYTES_1` to `OP_PUSHBYTES_75`: pushes 1 to 75 bytes, its opcode being their count.
        case pushBytes([UInt8])

        /// `OP_PUSHDATA1`: pushes up to 255 bytes, after a 1-byte count.
        case pushData1([UInt8])

        /// `OP_PUSHDATA2`: pushes up to 65,535 bytes, after a 2-byte count.
        case pushData2([UInt8])

        /// `OP_PUSHDATA4`: pushes up to 4,294,967,295 bytes, after a 4-byte count.
        case pushData4([UInt8])

        /// `OP_1NEGATE`: pushes the number -1.
        case oneNegate

        /// `OP_SUCCESSx` (BIP342): an opcode, given by its value, that makes a tapscript succeed, reserved for
        /// upgrades. Outside tapscript it's disabled or unknown, and fails the script.
        case success(UInt8)

        /// `OP_1` to `OP_16`: pushes the number 1 to 16 it carries.
        case constant(UInt8)

        /// `OP_NOP`: does nothing.
        case noOp

        /// `OP_IF`: runs the following operations, up to `OP_ELSE` or `OP_ENDIF`, if the top stack item, which it
        /// removes, is true.
        case `if`

        /// `OP_NOTIF`: runs the following operations, up to `OP_ELSE` or `OP_ENDIF`, if the top stack item, which it
        /// removes, is false.
        case notIf

        /// `OP_VERIF`: fails the script even when it isn't run.
        case verIf

        /// `OP_VERNOTIF`: fails the script even when it isn't run.
        case verNotIf

        /// `OP_ELSE`: runs the following operations, up to `OP_ENDIF`, if the preceding ones since `OP_IF`, `OP_NOTIF`
        /// or `OP_ELSE` didn't run.
        case `else`

        /// `OP_ENDIF`: ends an `OP_IF` or `OP_NOTIF` block.
        case endIf

        /// `OP_VERIFY`: fails the script unless the top stack item, which it removes, is true.
        case verify

        /// `OP_RETURN`: fails the script; an output script that starts with it is provably unspendable.
        case `return`

        /// `OP_TOALTSTACK`: moves the top stack item to the alternate stack.
        case toAltStack

        /// `OP_FROMALTSTACK`: moves the top alternate stack item to the stack.
        case fromAltStack

        /// `OP_2DROP`: removes the top two stack items.
        case twoDrop

        /// `OP_2DUP`: duplicates the top two stack items.
        case twoDup

        /// `OP_3DUP`: duplicates the top three stack items.
        case threeDup

        /// `OP_2OVER`: copies the third and fourth items from the top to the top.
        case twoOver

        /// `OP_2ROT`: moves the fifth and sixth items from the top to the top.
        case twoRot

        /// `OP_2SWAP`: swaps the top two pairs of items.
        case twoSwap

        /// `OP_IFDUP`: duplicates the top stack item if it's true.
        case ifDup

        /// `OP_DEPTH`: pushes the number of stack items.
        case depth

        /// `OP_DROP`: removes the top stack item.
        case drop

        /// `OP_DUP`: duplicates the top stack item.
        case dup

        /// `OP_NIP`: removes the second item from the top.
        case nip

        /// `OP_OVER`: copies the second item from the top to the top.
        case over

        /// `OP_PICK`: copies the item *n* back from the top, *n* being the top item, which it removes, to the top.
        case pick

        /// `OP_ROLL`: moves the item *n* back from the top, *n* being the top item, which it removes, to the top.
        case roll

        /// `OP_ROT`: moves the third item from the top to the top.
        case rot

        /// `OP_SWAP`: swaps the top two items.
        case swap

        /// `OP_TUCK`: copies the top item below the second one.
        case tuck

        /// `OP_CAT`: disabled; fails the script.
        case cat

        /// `OP_SUBSTR`: disabled; fails the script.
        case subStr

        /// `OP_LEFT`: disabled; fails the script.
        case left

        /// `OP_RIGHT`: disabled; fails the script.
        case right

        /// `OP_SIZE`: pushes the byte count of the top item, which it keeps.
        case size

        /// `OP_INVERT`: disabled; fails the script.
        case invert

        /// `OP_AND`: disabled; fails the script.
        case and

        /// `OP_OR`: disabled; fails the script.
        case or

        /// `OP_XOR`: disabled; fails the script.
        case xor

        /// `OP_EQUAL`: replaces the top two items with true if they're the same bytes, false otherwise.
        case equal

        /// `OP_EQUALVERIFY`: `OP_EQUAL` followed by `OP_VERIFY`.
        case equalVerify

        /// `OP_1ADD`: adds 1 to the top number.
        case oneAdd

        /// `OP_1SUB`: subtracts 1 from the top number.
        case oneSub

        /// `OP_2MUL`: disabled; fails the script.
        case twoMul

        /// `OP_2DIV`: disabled; fails the script.
        case twoDiv

        /// `OP_NEGATE`: negates the top number.
        case negate

        /// `OP_ABS`: replaces the top number with its absolute value.
        case abs

        /// `OP_NOT`: replaces the top number with 1 if it's 0, 0 otherwise.
        case not

        /// `OP_0NOTEQUAL`: replaces the top number with 0 if it's 0, 1 otherwise.
        case zeroNotEqual

        /// `OP_ADD`: replaces the top two numbers with their sum.
        case add

        /// `OP_SUB`: replaces the top two numbers with the second minus the first.
        case sub

        /// `OP_MUL`: disabled; fails the script.
        case mul

        /// `OP_DIV`: disabled; fails the script.
        case div

        /// `OP_MOD`: disabled; fails the script.
        case mod

        /// `OP_LSHIFT`: disabled; fails the script.
        case lShift

        /// `OP_RSHIFT`: disabled; fails the script.
        case rShift

        /// `OP_BOOLAND`: replaces the top two numbers with 1 if both aren't 0, 0 otherwise.
        case boolAnd

        /// `OP_BOOLOR`: replaces the top two numbers with 1 if either isn't 0, 0 otherwise.
        case boolOr

        /// `OP_NUMEQUAL`: replaces the top two numbers with 1 if they're equal, 0 otherwise.
        case numEqual

        /// `OP_NUMEQUALVERIFY`: `OP_NUMEQUAL` followed by `OP_VERIFY`.
        case numEqualVerify

        /// `OP_NUMNOTEQUAL`: replaces the top two numbers with 1 if they differ, 0 otherwise.
        case numNotEqual

        /// `OP_LESSTHAN`: replaces the top two numbers with 1 if the second is less than the first, 0 otherwise.
        case lessThan

        /// `OP_GREATERTHAN`: replaces the top two numbers with 1 if the second is greater than the first, 0 otherwise.
        case greaterThan

        /// `OP_LESSTHANOREQUAL`: replaces the top two numbers with 1 if the second is at most the first, 0 otherwise.
        case lessThanOrEqual

        /// `OP_GREATERTHANOREQUAL`: replaces the top two numbers with 1 if the second is at least the first, 0
        /// otherwise.
        case greaterThanOrEqual

        /// `OP_MIN`: replaces the top two numbers with the smaller one.
        case min

        /// `OP_MAX`: replaces the top two numbers with the larger one.
        case max

        /// `OP_WITHIN`: replaces the top three numbers, *x*, *min* and *max* from the deepest, with 1 if *min* ≤ *x* <
        /// *max*, 0 otherwise.
        case within

        /// `OP_RIPEMD160`: replaces the top item with its RIPEMD-160 hash.
        case ripemd160

        /// `OP_SHA1`: replaces the top item with its SHA-1 hash.
        case sha1

        /// `OP_SHA256`: replaces the top item with its SHA-256 hash.
        case sha256

        /// `OP_HASH160`: replaces the top item with its SHA-256 then RIPEMD-160 hash.
        case hash160

        /// `OP_HASH256`: replaces the top item with its double SHA-256 hash.
        case hash256

        /// `OP_CODESEPARATOR`: makes signatures checked after it commit only to the script after it (legacy and segwit
        /// v0), or to its position (tapscript).
        case codeSeparator

        /// `OP_CHECKSIG`: replaces a signature and a public key, the key on top, with true if the signature is valid
        /// for the transaction, false otherwise.
        case checkSig

        /// `OP_CHECKSIGVERIFY`: `OP_CHECKSIG` followed by `OP_VERIFY`.
        case checkSigVerify

        /// `OP_CHECKMULTISIG`: replaces a dummy element, *m* signatures, *m*, *n* public keys and *n* with true if the
        /// signatures match keys in order, false otherwise. Disabled in tapscript.
        case checkMultisig

        /// `OP_CHECKMULTISIGVERIFY`: `OP_CHECKMULTISIG` followed by `OP_VERIFY`. Disabled in tapscript.
        case checkMultisigVerify

        /// `OP_NOP1`: does nothing; reserved for upgrades.
        case noOp1

        /// `OP_CHECKLOCKTIMEVERIFY` (BIP65): fails the script unless the transaction's lock time has passed the top
        /// number, which it keeps.
        case checkLocktimeVerify

        /// `OP_CHECKSEQUENCEVERIFY` (BIP112): fails the script unless the input's relative lock time has passed the top
        /// number, which it keeps.
        case checkSequenceVerify

        /// `OP_NOP4`: does nothing; reserved for upgrades.
        case noOp4

        /// `OP_NOP5`: does nothing; reserved for upgrades.
        case noOp5

        /// `OP_NOP6`: does nothing; reserved for upgrades.
        case noOp6

        /// `OP_NOP7`: does nothing; reserved for upgrades.
        case noOp7

        /// `OP_NOP8`: does nothing; reserved for upgrades.
        case noOp8

        /// `OP_NOP9`: does nothing; reserved for upgrades.
        case noOp9

        /// `OP_NOP10`: does nothing; reserved for upgrades.
        case noOp10

        /// `OP_CHECKSIGADD` (BIP342): replaces a signature, a number and a public key with the number plus 1 if the
        /// signature is valid, the number otherwise. Tapscript only.
        case checkSigAdd

        /// An opcode, given by its value, with no meaning outside tapscript, where it's an `OP_SUCCESSx`; it fails the
        /// script.
        case unknown(UInt8)

        /// `OP_PUBKEYHASH`: a placeholder that never appears in a valid script; it fails the script.
        case pubKeyHash

        /// `OP_PUBKEY`: a placeholder that never appears in a valid script; it fails the script.
        case pubKey

        /// `OP_INVALIDOPCODE`: fails the script.
        case invalidOpCode
    }
}

extension Script.Operation {
    /// Sighash type annotations as rendered by Bitcoin Core's `ScriptToAsmStr()`.
    fileprivate static let sighashTypeAnnotations: [UInt8: String] = [
        0x01: "[ALL]", 0x81: "[ALL|ANYONECANPAY]",
        0x02: "[NONE]", 0x82: "[NONE|ANYONECANPAY]",
        0x03: "[SINGLE]", 0x83: "[SINGLE|ANYONECANPAY]",
    ]

    /// The data a push operation leaves on the stack, or `nil` if the operation isn't a push.
    public var pushedData: [UInt8]? {
        switch self {
        case .zero: []
        case .oneNegate: try! ScriptNumber(-1).data
        case .constant(let k): ScriptNumber(k).data
        case .pushBytes(let d), .pushData1(let d), .pushData2(let d), .pushData4(let d): d
        default: nil
        }
    }

    /// Whether the operation pushes data: a constant or a data push.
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
        case .pushData4(let data):
            return data.count > UInt16.max
        default:
            return true
        }
    }

    /// The `OP_SUCCESSx` opcode values that Bitcoin Core disables everywhere — including in unexecuted
    /// branches — rather than only when executed: `OP_CAT`, `OP_SUBSTR`, `OP_LEFT`, `OP_RIGHT`, `OP_INVERT`,
    /// `OP_AND`, `OP_OR`, `OP_XOR`, `OP_2MUL`, `OP_2DIV`, `OP_MUL`, `OP_DIV`, `OP_MOD`, `OP_LSHIFT` and
    /// `OP_RSHIFT`. All other `OP_SUCCESSx` values — `OP_RESERVED`, `OP_VER`, `OP_RESERVED1`, `OP_RESERVED2`
    /// and the unassigned ones — only fail the script when executed.
    static let disabledOpSuccesses: Set<UInt8> = [
        126, 127, 128, 129, 131, 132, 133, 134, 141, 142, 149, 150, 151, 152, 153,
    ]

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

    /// The shortest operation that pushes a number: `OP_1NEGATE`, `OP_0`, `OP_1`–`OP_16`, or a push of its script
    /// number encoding.
    public static func encodeMinimally(_ value: Int64) -> Script.Operation {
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

    /// The shortest operation that pushes a number: `OP_1NEGATE`, `OP_0`, `OP_1`–`OP_16`, or a push of its script
    /// number encoding.
    public static func encodeMinimally(_ value: Int) -> Script.Operation {
        encodeMinimally(Int64(value))
    }

    /// Bitcoin Core's `CScriptNum::serialize`: the shortest little-endian sign-and-magnitude encoding of `value`,
    /// for any 64-bit value (script arithmetic is limited to smaller numbers, but pushes aren't).
    private static func minimalNumberEncoding(_ value: Int64) -> [UInt8] {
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

    package static func encodeMinimally(_ data: Span<UInt8>) -> Script.Operation {
        encodeMinimally([UInt8](data.bytes))
    }

    /// The shortest operation that pushes `data`, as BIP62 rule 3 requires: a constant where one matches, otherwise the
    /// smallest push that fits.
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
        case (Int(UInt16.max) + 1)...(Int(exactly: UInt32.max) ?? .max): .pushData4(data)
        default: .invalidOpCode // More data than any push can carry.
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
            case (Int(UInt16.max) + 1)...(Int(exactly: UInt32.max) ?? .max): .pushData4(d)
            default: .invalidOpCode
            }
        default: .invalidOpCode
        }
    }
}
