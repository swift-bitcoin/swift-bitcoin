import BitcoinCrypto
import Crypto

import struct BinaryParsing.ParserSpan

/// Bitcoin SCRIPT execution runtime.
///
/// Use a single `ScriptRuntime` instance to run multiple scripts sequentially.
package struct ScriptRuntime {
    package init(
        _ config: ScriptConfig = .standard, tx: Transaction = .dummy, input: Int = 0, prevouts: [TransactionOutput] = []
    ) {
        self.config = config
        self.tx = tx
        self.input = input
        self.prevouts = prevouts
        self.sigVersion = .base
    }

    package let config: ScriptConfig
    package let tx: Transaction
    package let prevouts: [TransactionOutput]
    package private(set) var sigVersion: SigVersion

    // Internal state
    package internal(set) var input: Int {
        didSet {
            reset()
        }
    }

    /// BIP341
    private(set) var tapLeafHash = [UInt8]?.none

    /// The tapscript leaf version.
    ///
    /// Currently unused but keep it to facilitate future upgrades.
    private(set) var leafVersion = UInt8?.none

    let keyVersion: UInt8? = 0

    package private(set) var script: Script = .empty
    package internal(set) var stack: [[UInt8]] = []

    package private(set) var programCounter = 0
    package private(set) var opIndex = 0
    package internal(set) var nonPushOps = 0

    /// BIP342: Tapscript signature operations budget.
    /// Sigops limit The sigops in tapscripts do not count towards the block-wide limit of 80000 (weighted). Instead, there is a per-script sigops budget. The budget equals 50 + the total serialized size in bytes of the transaction input's witness (including the CompactSize prefix). Executing a signature opcode (OP_CHECKSIG, OP_CHECKSIGVERIFY, or OP_CHECKSIGADD) with a non-empty signature decrements the budget by 50. If that brings the budget below zero, the script fails immediately. Signature opcodes with unknown public key type and non-empty signature are also counted.
    var sigopBudget = 0

    /// BIP342: Whether an `OP_SUCCESSx` opcode made the last run tapscript succeed before executing, skipping
    /// the final stack check.
    package private(set) var tapscriptSucceeded = false

    /// Support for `OP_CHECKSIG` and `OP_CHECKSIGVERIFY`.
    var lastCodeSeparatorOffset = Int?.none

    /// BIP342
    var lastCodeSeparatorIndex = Int?.none

    /// Support for `OP_TOALTSTACK` and `OP_FROMALTSTACK`.
    var altStack = [[UInt8]]()

    /// Support for `OP_IF`, `OP_NOTIF`, `OP_ELSE` and `OP_ENDIF`.
    var pendingIfOps = [Bool?]()

    // Whether else is pending to appear for the last IF
    var pendingElseOps = [Bool]()

    /// We keep the sighash cache instance inbetween resets / runs / input index updates.
    var sighashCache = SignatureMessage.Taproot.Cache()

    var prevout: TransactionOutput {
        prevouts[input]
    }

    var currentOp: Script.Operation {
        script.ops[opIndex]
    }

    /// Support for `OP_IF`, `OP_NOTIF`, `OP_ELSE` and `OP_ENDIF`.
    var evaluateBranch: Bool {
        guard let lastEvaluatedIfResult = pendingIfOps.last(where: { $0 != nil }), let lastEvaluatedIfResult else {
            return true
        }
        return lastEvaluatedIfResult
    }

    /// BIP143
    var segwitScriptCode: [UInt8] {
        let scriptData = script.data
        // if the witnessScript contains any OP_CODESEPARATOR, the scriptCode is the witnessScript but removing everything up to and including the last executed OP_CODESEPARATOR before the signature checking opcode being executed, serialized as scripts inside CTxOut.
        guard let codesepOffset = lastCodeSeparatorOffset else { return scriptData }
        return Array(scriptData.dropFirst(codesepOffset + 1))
    }

    /// BIP342
    var codeSeparatorPosition: UInt32 {
        // https://bitcoin.stackexchange.com/questions/115695/what-are-the-last-bytes-for-in-a-taproot-script-path-sighash
        if let index = lastCodeSeparatorIndex { UInt32(index) } else { UInt32(0xffff_ffff) }
    }

    /// Evaluates the script with a new stack. All previous mutable state is reset.
    package mutating func run(
        _ newScript: Script, stack newStack: [[UInt8]] = [], sigVersion newSigVersion: SigVersion? = nil,
        leafVersion: UInt8? = nil, tapLeafHash: [UInt8]? = nil
    ) throws(ScriptError) {
        reset()
        script = newScript
        stack = newStack
        if let newSigVersion {
            sigVersion = newSigVersion
        }
        self.leafVersion = leafVersion
        self.tapLeafHash = tapLeafHash

        if sigVersion == .witnessV1 {
            let witness = tx.ins[input].witness
            sigopBudget = Script.sigopBudgetBase + (witness == [] ? 0 : witness.binarySize)
        }

        // BIP141
        if (sigVersion == .base || sigVersion == .witnessV0) && script.binarySize > Script.maxScriptSize {
            throw ScriptError.scriptSizeLimitExceeded
        }

        // BIP342: `OP_SUCCESS` — Bitcoin Core's `ExecuteWitnessScript` scans for it before anything else, so it
        // overrides even the initial stack limits, and the final stack check doesn't apply afterwards.
        if sigVersion == .witnessV1 {
            if script.ops.contains(where: { if case .success(_) = $0 { true } else { false } }) {
                if config.contains(.discourageOpSuccess) {
                    throw ScriptError.disallowedOpSuccess
                }
                tapscriptSucceeded = true
                return // Do not run the script.
            }

            // BIP342: Stack + altstack element count limit The existing limit of 1000 elements in the stack and altstack together after every executed opcode remains. It is extended to also apply to the size of initial stack.
            if stack.count > Script.maxStackElements {
                throw ScriptError.initialStackLimitExceeded
            }
        }

        // BIP141: The witnessScript is deserialized, and executed after normal script evaluation with the remaining witness stack (≤ 520 bytes for each stack item).
        // BIP342: Stack element size limit The existing limit of maximum 520 bytes per stack element remains, both in the initial stack and in push opcodes.
        guard sigVersion == .base || stack.allSatisfy({ $0.count <= Script.maxStackElementSize }) else {
            throw ScriptError.initialStackMaxElementSizeExceeded
        }

        // A script whose tail doesn't parse — such as a push announcing more data than follows it — fails when
        // run, in every script version: Bitcoin Core's GetOp fails reading it (BAD_OPCODE). An OP_SUCCESSx
        // opcode, checked above for tapscripts, takes precedence and succeeds without reading the tail.
        guard script.unparsable.isEmpty else { throw ScriptError.unknownOperation }

        for op in script.ops {
            // A push of more than 520 bytes fails the script wherever it appears, executed or not: Bitcoin Core
            // checks the read push data before any branch or execution consideration (PUSH_SIZE).
            if let pushedData = op.pushedData, pushedData.count > Script.maxStackElementSize {
                throw ScriptError.stackMaxElementSizeExceeded
            }

            // .success(80) == .reserved for base and witnessV0
            if (sigVersion == .base || sigVersion == .witnessV0) && !op.isPush && op != .success(80) {
                nonPushOps += 1
                guard nonPushOps <= Script.maxOps else {
                    throw ScriptError.operationsLimitExceeded
                }
            }

            // Execute the op.
            try execute(op)

            // BIP141
            // BIP342: Stack + altstack element count limit The existing limit of 1000 elements in the stack and altstack together after every executed opcode remains — in every script version, as in Bitcoin Core.
            if stack.count + altStack.count > Script.maxStackElements {
                throw ScriptError.stacksLimitExceeded
            }
            programCounter += op.binarySize
            opIndex += 1
        }
        guard pendingIfOps.isEmpty, pendingElseOps.isEmpty else {
            throw ScriptError.malformedIfElseEndIf
        }
    }

    /// Except stack, cache and input index
    private mutating func reset() {
        let copy = ScriptRuntime(config, tx: tx, prevouts: prevouts)
        programCounter = copy.programCounter
        opIndex = copy.opIndex
        nonPushOps = copy.nonPushOps
        sigopBudget = copy.sigopBudget
        tapscriptSucceeded = copy.tapscriptSucceeded
        lastCodeSeparatorOffset = copy.lastCodeSeparatorOffset
        lastCodeSeparatorIndex = copy.lastCodeSeparatorIndex
        altStack = copy.altStack
        pendingIfOps = copy.pendingIfOps
        pendingElseOps = copy.pendingElseOps
    }

    /// Support for `OP_CHECKSIG` and `OP_CHECKSIGVERIFY`. Legacy scripts only.
    func getScriptCode(sigs: [[UInt8]]) throws(ScriptError) -> [UInt8] {
        precondition(sigVersion == .base)
        let scriptData = lastCodeSeparatorOffset.map { Array(script.data.dropFirst($0 + 1)) } ?? script.data

        var scriptCode = [UInt8]()
        scriptCode.reserveCapacity(scriptData.count)
        let bytes = scriptData.span.bytes
        var offset = 0
        while offset < bytes.byteCount {
            var input = ParserSpan(bytes.extracting(offset..<bytes.byteCount))
            guard let op = try? Script.Operation(parsing: &input) else {
                // As in Bitcoin Core's `FindAndDelete` and script code serialization, bytes from the first one that
                // doesn't parse are kept as they are.
                scriptCode.append(contentsOf: scriptData[offset...])
                break
            }

            var operationContainsSignature = false
            for sig in sigs {
                if !sig.isEmpty, op == .pushBytes(sig) {
                    operationContainsSignature = true
                    if config.contains(.constantScriptCode) {
                        throw ScriptError.nonConstantScript
                    }
                    break
                }
            }

            if op != Script.Operation.codeSeparator && !operationContainsSignature // Equivalent to FindAndDelete
            {
                scriptCode.append(contentsOf: scriptData[offset..<offset + op.binarySize])
            }
            offset += op.binarySize
        }
        return scriptCode
    }

    /// BIP342
    mutating func checkSigopBudget() throws(ScriptError) {
        sigopBudget -= Script.sigopBudgetDecrement
        if sigopBudget < 0 { throw ScriptError.sigopBudgetExceeded }
    }

    // TODO-028: Expose public interpreter that enforces script limits
    private mutating func execute(_ op: Script.Operation) throws(ScriptError) {
        // Parsed operations always are; one built by hand may not be.
        guard op.isEncodable else { throw ScriptError.unknownOperation }

        // If branch consideration
        if !evaluateBranch {
            switch op {
            // Bitcoin Core skips most opcodes when the branch isn't executed, and only runs the ones that
            // manage the branch nesting — plus, unconditionally, the disabled ones (checked below) and
            // `OP_VERIF`/`OP_VERNOTIF`, which are within `OP_IF`…`OP_ENDIF`'s opcode range.
            case .success(let k) where !Script.Operation.disabledOpSuccesses.contains(k):
                return
            case .if, .notIf, .else, .endIf, .verIf, .verNotIf, .codeSeparator, .success(_):
                break
            default: return
            }
        }

        switch op {
        case .zero: opConstant(0)
        case .pushBytes(let d), .pushData1(let d), .pushData2(let d), .pushData4(let d): try opPushBytes(data: d)
        case .oneNegate: op1Negate()
        case .success(let k):
            if sigVersion == .base || sigVersion == .witnessV0 {
                // The disabled opcodes fail everywhere; the others — `OP_RESERVED`, `OP_VER`, `OP_RESERVED1`,
                // `OP_RESERVED2` and the unassigned ones — only fail the script when executed.
                if Script.Operation.disabledOpSuccesses.contains(k) {
                    throw ScriptError.disabledOperation
                } else {
                    throw ScriptError.unknownOperation
                }
            } else {
                preconditionFailure()
            }
        case .constant(let k): opConstant(k)
        case .noOp: break
        case .if: try opIf()
        case .notIf: try opIf(isNotIf: true)
        case .verIf, .verNotIf: throw ScriptError.disabledOperation
        case .else: try opElse()
        case .endIf: try opEndIf()
        case .verify: try opVerify()
        case .return: throw ScriptError.disabledOperation
        case .toAltStack: try opToAltStack()
        case .fromAltStack: try opFromAltStack()
        case .twoDrop: try op2Drop()
        case .twoDup: try op2Dup()
        case .threeDup: try op3Dup()
        case .twoOver: try op2Over()
        case .twoRot: try op2Rot()
        case .twoSwap: try op2Swap()
        case .ifDup: try opIfDup()
        case .depth: try opDepth()
        case .drop: try opDrop()
        case .dup: try opDup()
        case .nip: try opNip()
        case .over: try opOver()
        case .pick: try opPick()
        case .roll: try opRoll()
        case .rot: try opRot()
        case .swap: try opSwap()
        case .tuck: try opTuck()
        case .cat: throw ScriptError.disabledOperation
        case .subStr: throw ScriptError.disabledOperation
        case .left: throw ScriptError.disabledOperation
        case .right: throw ScriptError.disabledOperation
        case .size: try opSize()
        case .invert: throw ScriptError.disabledOperation
        case .and: throw ScriptError.disabledOperation
        case .or: throw ScriptError.disabledOperation
        case .xor: throw ScriptError.disabledOperation
        case .equal: try opEqual()
        case .equalVerify: try opEqualVerify()
        case .oneAdd: try op1Add()
        case .oneSub: try op1Sub()
        case .twoMul: throw ScriptError.disabledOperation
        case .twoDiv: throw ScriptError.disabledOperation
        case .negate: try opNegate()
        case .abs: try opAbs()
        case .not: try opNot()
        case .zeroNotEqual: try op0NotEqual()
        case .add: try opAdd()
        case .sub: try opSub()
        case .mul: throw ScriptError.disabledOperation
        case .div: throw ScriptError.disabledOperation
        case .mod: throw ScriptError.disabledOperation
        case .lShift: throw ScriptError.disabledOperation
        case .rShift: throw ScriptError.disabledOperation
        case .boolAnd: try opBoolAnd()
        case .boolOr: try opBoolOr()
        case .numEqual: try opNumEqual()
        case .numEqualVerify: try opNumEqualVerify()
        case .numNotEqual: try opNumNotEqual()
        case .lessThan: try opLessThan()
        case .greaterThan: try opGreaterThan()
        case .lessThanOrEqual: try opLessThanOrEqual()
        case .greaterThanOrEqual: try opGreaterThanOrEqual()
        case .min: try opMin()
        case .max: try opMax()
        case .within: try opWithin()
        case .ripemd160: try opRIPEMD160()
        case .sha1: try opSHA1()
        case .sha256: try opSHA256()
        case .hash160: try opHash160()
        case .hash256: try opHash256()
        case .codeSeparator: try opCodeSeparator()
        case .checkSig: try opCheckSig()
        case .checkSigVerify: try opCheckSigVerify()
        case .checkMultisig:
            guard sigVersion == .base || sigVersion == .witnessV0 else {
                throw ScriptError.tapscriptCheckMultisigDisabled
            }
            try opCheckMultisig()
        case .checkMultisigVerify:
            guard sigVersion == .base || sigVersion == .witnessV0 else {
                throw ScriptError.tapscriptCheckMultisigDisabled
            }
            try opCheckMultisigVerify()
        case .noOp1: if config.contains(.discourageUpgradableNoOps) { throw ScriptError.disallowedNoOp }
        case .checkLocktimeVerify:
            guard config.contains(.checkLocktimeVerify) else { break }
            try opCheckLocktimeVerify()
        case .checkSequenceVerify:
            guard config.contains(.checkSequenceVerify) else { break }
            try opCheckSequenceVerify()
        case .noOp4, .noOp5, .noOp6, .noOp7, .noOp8, .noOp9, .noOp10:
            if config.contains(.discourageUpgradableNoOps) { throw ScriptError.disallowedNoOp }
        case .checkSigAdd:
            guard sigVersion == .witnessV1 else { throw ScriptError.unknownOperation }
            try opCheckSigAdd()
        case .unknown(_): throw ScriptError.unknownOperation
        case .pubKeyHash: throw ScriptError.disabledOperation
        case .pubKey: throw ScriptError.disabledOperation
        case .invalidOpCode: throw ScriptError.disabledOperation
        }
    }

    mutating func getUnaryNumericParam() throws(ScriptError) -> ScriptNumber {
        let first = try getUnaryParam()
        let minimal = config.contains(.minimalData)
        let a = try ScriptNumber(first, minimal: minimal)
        return a
    }

    mutating func getUnaryParam(keep: Bool = false) throws(ScriptError) -> [UInt8] {
        guard let param = stack.last else {
            throw ScriptError.missingStackArgument
        }
        if !keep { stack.removeLast() }
        return param
    }

    mutating func getBinaryNumericParams() throws(ScriptError) -> (ScriptNumber, ScriptNumber) {
        let (first, second) = try getBinaryParams()
        let minimal = config.contains(.minimalData)
        let a = try ScriptNumber(first, minimal: minimal)
        let b = try ScriptNumber(second, minimal: minimal)
        return (a, b)
    }

    mutating func getBinaryParams() throws(ScriptError) -> ([UInt8], [UInt8]) {
        guard stack.count > 1 else {
            throw ScriptError.missingStackArgument
        }
        let second = stack.removeLast()
        let first = stack.removeLast()
        return (first, second)
    }

    mutating func getTernaryNumericParams() throws(ScriptError) -> (ScriptNumber, ScriptNumber, ScriptNumber) {
        let (first, second, third) = try getTernaryParams()
        let minimal = config.contains(.minimalData)
        let a = try ScriptNumber(first, minimal: minimal)
        let b = try ScriptNumber(second, minimal: minimal)
        let c = try ScriptNumber(third, minimal: minimal)
        return (a, b, c)
    }

    mutating func getTernaryParams() throws(ScriptError) -> ([UInt8], [UInt8], [UInt8]) {
        guard stack.count > 2 else {
            throw ScriptError.missingStackArgument
        }
        let third = stack.removeLast()
        let (first, second) = try getBinaryParams()
        return (first, second, third)
    }

    mutating func getQuaternaryParams() throws(ScriptError) -> ([UInt8], [UInt8], [UInt8], [UInt8]) {
        guard stack.count > 3 else {
            throw ScriptError.missingStackArgument
        }
        let fourth = stack.removeLast()
        let (first, second, third) = try getTernaryParams()
        return (first, second, third, fourth)
    }

    mutating func getSenaryParams() throws(ScriptError) -> ([UInt8], [UInt8], [UInt8], [UInt8], [UInt8], [UInt8]) {
        guard stack.count > 5 else {
            throw ScriptError.missingStackArgument
        }
        let sixth = stack.removeLast()
        let fifth = stack.removeLast()
        let (first, second, third, fourth) = try getQuaternaryParams()
        return (first, second, third, fourth, fifth, sixth)
    }
}
