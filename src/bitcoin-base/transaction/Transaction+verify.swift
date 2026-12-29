import BitcoinCrypto
import Crypto
import Foundation

private let taprootControlBaseSize = 33
private let taprootControlNodeSize = 32

/// Transaction inputs/scripts verification.
extension Transaction {
    // MARK: - Instance Methods

    /// An error from verifying a transaction's scripts.
    public enum ScriptVerificationError: Error, Equatable, Sendable {
        /// There isn't exactly one previous output per input.
        case prevoutsMismatch

        /// The scripts of the input at index `input` fail, with `error`.
        case scriptFailure(input: Int, error: ScriptError)
    }

    /// Checks that each input can spend its previous output: runs the input's script, the previous output's script
    /// and, for P2SH, segwit and taproot outputs, the redeem script, witness script or tapscript, as consensus does.
    ///
    /// - Parameters:
    ///   - prevouts: The outputs the transaction spends, one per input and in the same order.
    ///   - config: The script verification rules to apply. ``ScriptConfig/standard`` adds policy rules to the
    ///     ones consensus enforces.
    /// - Throws: ``ScriptVerificationError/prevoutsMismatch`` unless there's one previous output per input, and
    ///   ``ScriptVerificationError/scriptFailure(input:error:)`` for the first input whose scripts fail.
    public func verifyScripts(
        prevouts: [TransactionOutput], config: ScriptConfig = .standard
    ) throws(ScriptVerificationError) {
        guard prevouts.count == ins.count else { throw .prevoutsMismatch }
        var runtime = ScriptRuntime(config, tx: self, prevouts: prevouts)
        for i in ins.indices {
            runtime.input = i
            do throws(ScriptError) {
                try verifyScript(&runtime)
            } catch {
                throw .scriptFailure(input: i, error: error)
            }
        }
    }

    /// Initial simplified version of transaction verification that allows for script execution.
    func verifyScript(_ runtime: inout ScriptRuntime) throws(ScriptError) {
        let input = runtime.input
        let prevouts = runtime.prevouts
        let config = runtime.config

        guard runtime.tx == self, prevouts.count == ins.count, ins.indices.contains(input) else {
            throw ScriptError.prevoutsMismatch
        }

        let scriptSig = ins[input].script
        let scriptPubKey = prevouts[input].script

        // BIP16
        let isPayToScriptHash = config.contains(.payToScriptHash) && scriptPubKey.isPayToScriptHash

        // BIP141
        let isNativeSegwit = config.contains(.witness) && scriptPubKey.isSegwit
        let isSegwit: Bool
        let witnessVersion: Int?
        let witnessProgram: [UInt8]?

        // The scriptSig must be exactly empty or validation fails.
        if isNativeSegwit && !scriptSig.isEmpty {
            throw ScriptError.scriptSigNotEmpty
        }

        // BIP62, BIP16
        if config.contains(.pushOnly) || isPayToScriptHash {
            try scriptSig.checkPushOnly()
        }

        if isNativeSegwit {
            isSegwit = true
            witnessVersion = scriptPubKey.witnessVersion
            witnessProgram = scriptPubKey.witnessProgram
        } else {
            // Execute scriptSig
            try runtime.run(scriptSig, sigVersion: .base)
            let stackTmp = runtime.stack // BIP16

            // scriptSig and scriptPubKey must be evaluated sequentially on the same stack rather than being simply concatenated (see CVE-2010-5141)
            try runtime.run(scriptPubKey, stack: stackTmp)
            // Bitcoin Core requires a non-empty stack whose top element is true (EVAL_FALSE_NO_RESULT / EVAL_FALSE).
            guard let last = runtime.stack.last, ScriptBool(last).value else {
                throw ScriptError.falseReturned
            }

            // BIP16
            if isPayToScriptHash {
                var stack = stackTmp
                guard let data = stack.popLast(), let redeemScript = try? Script(data) else { preconditionFailure() }

                // BIP141 - P2SH witness program. Bitcoin Core only interprets the redeem script as one under the
                // `witness` flag; without it the redeem script runs as an ordinary script.
                if config.contains(.witness), redeemScript.isSegwit {
                    isSegwit = true
                    witnessVersion = redeemScript.witnessVersion
                    witnessProgram = redeemScript.witnessProgram

                    // The scriptSig must be exactly a push of the BIP16 redeemScript or validation fails.
                    if !stack.isEmpty {
                        // We already checked that scriptSig was push only.
                        throw ScriptError.scriptSigTooManyPushes
                    }
                } else {
                    isSegwit = false
                    witnessVersion = nil
                    witnessProgram = nil

                    try runtime.run(redeemScript, stack: stack)
                    // Bitcoin Core requires a non-empty stack whose top element is true (EVAL_FALSE_NO_RESULT / EVAL_FALSE).
                    guard let last = runtime.stack.last, ScriptBool(last).value else {
                        throw ScriptError.falseReturned
                    }
                }
            } else {
                isSegwit = false
                witnessVersion = nil
                witnessProgram = nil
            }

            if !isSegwit && config.contains(.cleanStack) && runtime.stack.count != 1 { // BIP62, BIP16
                throw ScriptError.uncleanStack
            }
        }

        // BIP141: under the witness rules, a witness on an input whose previous output isn't a witness program
        // is unexpected, and fails verification.
        if config.contains(.witness), !isSegwit, !ins[input].witness.stack.isEmpty {
            throw ScriptError.unexpectedWitness
        }

        // BIP141
        if isSegwit {
            guard let witnessVersion, let witnessProgram else { preconditionFailure() }
            if witnessVersion == 0 {
                try verifyWitness(&runtime, witnessVersion: witnessVersion, witnessProgram: witnessProgram)
            } else if witnessVersion == 1 && witnessProgram.count == PublicKey.xOnlyLength && !isPayToScriptHash {
                // BIP341
                try verifyTaproot(&runtime, witnessVersion: witnessVersion, witnessProgram: witnessProgram)
            } else if witnessVersion == 1 && witnessProgram == Script.anchorProgram {
                // Pay-to-Anchor - Skip
            } else if config.contains(.discourageUpgradableWitnessProgram) {
                throw ScriptError.disallowedWitnessVersion
            }
            // If the version byte is 2 to 16, no further interpretation of the witness program or witness stack happens
        }
    }

    private func verifyWitness(_ runtime: inout ScriptRuntime, witnessVersion: Int, witnessProgram: [UInt8])
        throws(ScriptError)
    {
        let input = runtime.input

        var stack = ins[input].witness.stack

        if witnessProgram.count == Hash160.Digest.byteCount /* 20 */ {
            // If the version byte is 0, and the witness program is 20 bytes: It is interpreted as a pay-to-witness-public-key-hash (P2WPKH) program.

            // BIP141: The witness must consist of exactly 2 items (≤ 520 bytes each). The first one a signature, and the second one a public key.
            // The `≤ 520` part is checked by ``Script.run()``.
            guard stack.count == 2 else {
                throw ScriptError.initialStackLimitExceeded
            }

            // For P2WPKH witness program, the scriptCode is 0x1976a914{20-byte-pubkey-hash}88ac.
            let witnessScript = Script.segwitPKHScriptCode(witnessProgram)

            try runtime.run(witnessScript, stack: stack, sigVersion: .witnessV0)

            // The verification must result in a single TRUE on the stack.
            guard runtime.stack.count == 1, let last = runtime.stack.last, ScriptBool(last).value else {
                throw ScriptError.falseReturned
            }
        } else if witnessProgram.count == SHA256.Digest.byteCount /* 32 */ {
            // If the version byte is 0, and the witness program is 32 bytes: It is interpreted as a pay-to-witness-script-hash (P2WSH) program.

            // BIP141: The witnessScript (≤ 10,000 bytes) is popped off the initial witness stack.
            guard let witnessScriptRaw = stack.popLast() else {
                throw ScriptError.missingWitness
            }
            // This check is repeated inside ``Script.run()``.
            if witnessScriptRaw.count > Script.maxScriptSize {
                throw ScriptError.scriptSizeLimitExceeded
            }

            // SHA256 of the witnessScript must match the 32-byte witness program.
            guard SHA256.hash(data: witnessScriptRaw).elementsEqual(witnessProgram) else {
                throw ScriptError.wrongWitnessScriptHash
            }

            guard let witnessScript = try? Script(witnessScriptRaw) else { preconditionFailure() }
            try runtime.run(witnessScript, stack: stack, sigVersion: .witnessV0)

            // The script must not fail, and result in exactly a single TRUE on the stack.
            guard runtime.stack.count == 1, let last = runtime.stack.last, ScriptBool(last).value else {
                throw ScriptError.falseReturned
            }
        } else {
            // If the version byte is 0, but the witness program is neither 20 nor 32 bytes, the script must fail.
            throw ScriptError.witnessProgramWrongLength
        }
    }

    /// BIP341, BIP342
    private func verifyTaproot(_ runtime: inout ScriptRuntime, witnessVersion: Int, witnessProgram: [UInt8])
        throws(ScriptError)
    {
        let input = runtime.input
        let prevouts = runtime.prevouts
        let config = runtime.config

        let witness = ins[input].witness
        guard config.contains(.taproot) else { return }

        var stack = witness.stack
        // Fail if the witness stack has 0 elements.
        if stack.count == 0 { throw ScriptError.missingTaprootWitness }

        // In this case it is the key (aka taproot output key q)
        let outputKeyData = witnessProgram

        // this last element is called annex a and is removed from the witness stack
        if witness.taprootAnnex != nil { stack.removeLast() }

        // If there is exactly one element left in the witness stack, key path spending is used:
        if stack.count == 1 {
            let extendedSig = try SchnorrSignature.Extended(stack[0])
            // SIGHASH_SINGLE without a corresponding output has no signature hash (BIP341).
            if let type = extendedSig.sighashType, type.isSingle, input >= outs.count {
                throw ScriptError.invalidSchnorrSighashType
            }
            let sighash = SignatureHash.Taproot(
                tx: self, input: input, sighashType: extendedSig.sighashType, prevouts: prevouts,
                sighashCache: &runtime.sighashCache
            ).data
            // As in Bitcoin Core, an output key that isn't on the curve is checked last, and fails like a bad signature.
            guard let pubkey = PublicKey(xOnly: witnessProgram),
                pubkey.isValidSignature(extendedSig.signature, forHash: sighash.span)
            else {
                throw ScriptError.invalidSchnorrSignature
            }
            return
        }

        // If there are at least two witness elements left, script path spending is used:
        // The last stack element is called the control block c
        let control = stack.removeLast()

        // control block c, and must have length 33 + 32m, for a value of m that is an integer between 0 and 128, inclusive. Fail if it does not have such a length.
        guard
            control.count >= taprootControlBaseSize
                && (control.count - taprootControlBaseSize) % taprootControlNodeSize == 0
                && (control.count - taprootControlBaseSize) / taprootControlNodeSize <= 128
        else {
            throw ScriptError.invalidTapscriptControlBlock
        }

        // Call the second-to-last stack element s, the script.
        // The script as defined in BIP341 (i.e., the penultimate witness stack element after removing the optional annex) is called the tapscript
        let tapscriptData = stack.removeLast()

        // Let p = c[1:33] and let P = lift_x(int(p)) where lift_x and [:] are defined as in BIP340. Fail if this point is not on the curve.
        // q is referred to as taproot output key and p as taproot internal key.
        // Fail if this point is not on the curve.
        guard let internalKey = PublicKey(xOnly: control.span.extracting(1..<(1 + PublicKey.xOnlyLength))) else {
            throw ScriptError.invalidTaprootPublicKey
        }

        // Let v = c[0] & 0xfe and call it the leaf version
        let leafVersion = control[0] & Witness.taprootLeafMask

        // Let k0 = hashTapLeaf(v || compact_size(size of s) || s); also call it the tapleaf hash.
        let tapLeafHash = tapLeafHash(version: leafVersion, script: tapscriptData.span)

        // Compute the Merkle root from the leaf and the provided path.
        let merkleRoot = computeMerkleRoot(controlBlock: control, tapLeafHash: tapLeafHash)

        let tweak = internalKey.tapTweak(merkleRoot: merkleRoot)

        // Verify that the output pubkey matches the tweaked internal pubkey, after correcting for parity.
        //let parity = (control[0] & 0x01) != 0
        let hasEvenY = (control[0] & 0x01) == 0

        // An output key that is not on the curve never matches the tweaked internal key.
        guard
            let outputKey = PublicKey(xOnly: outputKeyData, hasEvenY: hasEvenY),
            internalKey.checkTweak(tweak, outputKey: outputKey)
        else {
            throw ScriptError.invalidTaprootTweak
        }

        // BIP 342 Tapscript - https://github.com/bitcoin/bips/blob/master/bip-0342.mediawiki
        // The leaf version is 0xc0 (i.e. the first byte of the last witness element after removing the optional annex is 0xc0 or 0xc1), marking it as a tapscript spend.
        guard leafVersion == Witness.taprootLeafTapscript else {
            if config.contains(.discourageUpgradableTaprootVersion) {
                throw ScriptError.disallowedTaprootVersion
            }
            return
        }

        guard let tapscript = try? Script(tapscriptData) else { preconditionFailure() }

        // The tapscript is executed according to the rules in the following section, with the initial stack as input.
        // If execution fails for any reason, fail.
        try runtime.run(
            tapscript, stack: stack, sigVersion: .witnessV1, leafVersion: leafVersion, tapLeafHash: tapLeafHash)

        // An `OP_SUCCESSx` opcode made the script succeed before executing (BIP342): no final stack check applies.
        if runtime.tapscriptSucceeded { return }

        // If the execution results in anything but exactly one element on the stack which evaluates to true with CastToBool(), fail.
        guard runtime.stack.count == 1, let last = runtime.stack.last, ScriptBool(last).value else {
            throw ScriptError.falseReturned
        }
    }
}

private func computeMerkleRoot(controlBlock: [UInt8], tapLeafHash: [UInt8]) -> [UInt8] {
    let pathLen = (controlBlock.count - taprootControlBaseSize) / taprootControlNodeSize
    var k = tapLeafHash
    for i in 0..<pathLen {
        let startIndex = controlBlock.startIndex.advanced(by: taprootControlBaseSize + taprootControlNodeSize * i)
        let endIndex = startIndex.advanced(by: taprootControlNodeSize)
        let node = controlBlock[startIndex..<endIndex] // ArraySlice view (no copy)
        let nodeSpan = controlBlock.span.extracting(startIndex..<endIndex)
        var hasher = SHA256.Tag.tapBranch.makeHasher()
        if k.lexicographicallyPrecedes(node) {
            hasher.update(bytes: k.span.bytes)
            hasher.update(bytes: nodeSpan.bytes)
        } else {
            hasher.update(bytes: nodeSpan.bytes)
            hasher.update(bytes: k.span.bytes)
        }
        k = [UInt8](hasher.finalize())
    }
    return k
}
