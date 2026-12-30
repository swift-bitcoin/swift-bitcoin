import BitcoinCrypto
import Crypto
import Foundation

extension ScriptRuntime {
    /// The entire transaction's outputs, inputs, and script (from the most recently-executed `OP_CODESEPARATOR` to the end) are hashed. The signature used by `OP_CHECKSIG` must be a valid signature for this hash and public key. If it is, `1` is returned, `0` otherwise.
    mutating func opCheckSig() throws(ScriptError) {
        let (sig, pubkeyData) = try getBinaryParams()

        if sigVersion == .witnessV1 {
            let result = try checkSigSchnorr(sig, pubkeyData)
            stack.append(ScriptBool(result).data)
            return
        }

        let scriptCode = try sigVersion == .base ? getScriptCode(sigs: [sig]) : segwitScriptCode
        let result = try checkSigECDSA(sig, pubkeyData, scriptCode: scriptCode)
        if !result && config.contains(.nullFail) && !sig.isEmpty {
            throw ScriptError.signatureNotEmpty
        }
        stack.append(ScriptBool(result).data)
    }

    /// Same as `OP_CHECKSIG`, but `OP_VERIFY` is executed afterward.
    mutating func opCheckSigVerify() throws(ScriptError) {
        try opCheckSig()
        try opVerify()
    }

    /// Compares the first signature against each public key until it finds an ECDSA match. Starting with the subsequent public key, it compares the second signature against each remaining public key until it finds an ECDSA match. The process is repeated until all signatures have been checked or not enough public keys remain to produce a successful result. All signatures need to match a public key. Because public keys are not checked again if they fail any signature comparison, signatures must be placed in the `scriptSig` using the same order as their corresponding public keys were placed in the `scriptPubKey` or `redeemScript`. If all signatures are valid, `1` is returned, `0` otherwise. Due to a bug, one extra unused value is removed from the stack.
    mutating func opCheckMultisig() throws(ScriptError) {
        let (pubkeys, sigs) = try getCheckMultisigParams()

        let scriptCode = try sigVersion == .base ? getScriptCode(sigs: sigs) : segwitScriptCode
        var keysCount = pubkeys.count
        var sigsCount = sigs.count
        var keyIndex = pubkeys.startIndex
        var sigIndex = sigs.startIndex
        var success = true
        while success && sigsCount > 0 {
            if try checkSigECDSA(sigs[sigIndex], pubkeys[keyIndex], scriptCode: scriptCode) {
                sigIndex += 1
                sigsCount -= 1
            }
            keyIndex += 1
            keysCount -= 1

            // If there are more signatures left than keys left,
            // then too many signatures have failed. Exit early,
            // without checking any further signatures.
            if sigsCount > keysCount {
                success = false
            }
        }

        if !success && config.contains(.nullFail) && !sigs.allSatisfy(\.isEmpty) {
            throw ScriptError.signatureNotEmpty
        }

        // Bitcoin Core's bug: one more element than the arguments, the dummy, is removed.
        let dummyValue = stack.removeLast()
        if config.contains(.nullDummy), !dummyValue.isEmpty {
            throw ScriptError.dummyValueNotNull
        }

        stack.append(ScriptBool(success).data)
    }

    /// Same as `OP_CHECKMULTISIG`' but `OP_VERIFY` is executed afterward.
    mutating func opCheckMultisigVerify() throws(ScriptError) {
        try opCheckMultisig()
        try opVerify()
    }

    /// BIP342: Three values are popped from the stack. The integer n is incremented by one and returned to the stack if the signature is valid for the public key and transaction. The integer n is returned to the stack unchanged if the signature is the empty vector (OP_0). In any other case, the script is invalid. This opcode is only available in tapscript.
    mutating func opCheckSigAdd() throws(ScriptError) {
        // If fewer than 3 elements are on the stack, the script MUST fail and terminate immediately.
        let (sig, nData, pubkeyData) = try getTernaryParams()

        var n = try ScriptNumber(nData, minimal: config.contains(.minimalData))
        guard n.binarySize <= 4 else {
            // - If n is larger than 4 bytes, the script MUST fail and terminate immediately.
            throw ScriptError.invalidCheckSigAddArgument
        }

        let result = try checkSigSchnorr(sig, pubkeyData)

        // If the script did not fail and terminate before this step, regardless of the public key type:
        if !result {
            // If the signature is the empty vector:
            // For OP_CHECKSIGADD, a CScriptNum with value n is pushed onto the stack, and execution continues with the next opcode.
            stack.append(nData)
        } else {
            // If the signature is not the empty vector, the opcode is counted towards the sigops budget (see further).
            // For OP_CHECKSIGADD, a CScriptNum with value of n + 1 is pushed onto the stack.
            try n.add(.one)
            stack.append(n.data)
        }
    }

    /// The input is hashed twice: first with SHA-256 and then with RIPEMD-160.
    mutating func opHash160() throws(ScriptError) {
        let first = try getUnaryParam()
        stack.append([UInt8](Hash160.hash(data: first)))
    }

    /// The input is hashed twice with SHA-256.
    mutating func opHash256() throws(ScriptError) {
        let first = try getUnaryParam()
        stack.append([UInt8](SHA256d.hash(data: first)))
    }

    /// The input is hashed using RIPEMD-160.
    mutating func opRIPEMD160() throws(ScriptError) {
        let first = try getUnaryParam()
        stack.append([UInt8](RIPEMD160.hash(data: first)))
    }

    /// The input is hashed using SHA-1.
    mutating func opSHA1() throws(ScriptError) {
        let first = try getUnaryParam()
        stack.append([UInt8](SHA1.hash(data: first)))
    }

    /// The input is hashed using SHA-256.
    mutating func opSHA256() throws(ScriptError) {
        let first = try getUnaryParam()
        stack.append([UInt8](SHA256.hash(data: first)))
    }

    /// Removes `OP_CHECKMULTISIG`'s arguments from the stack, as Bitcoin Core's `EvalScript` checks them: the key
    /// count, the keys, the signature count and the signatures, in that order from the top. The dummy element
    /// below them must be there, and stays on the stack.
    ///
    /// - Returns: The public keys and the signatures, each in the order they're checked.
    private mutating func getCheckMultisigParams() throws(ScriptError) -> (pubkeys: [[UInt8]], sigs: [[UInt8]]) {
        let minimal = config.contains(.minimalData)
        guard let keysCountData = stack.last else { throw ScriptError.missingMultisigArgument }
        guard let n = Int(exactly: try ScriptNumber(keysCountData, minimal: minimal).value) else {
            throw ScriptError.maxPublicKeysExceeded
        }
        guard n >= 0, n <= Script.maxMultisigPubkeys else { throw ScriptError.maxPublicKeysExceeded }
        nonPushOps += n
        guard nonPushOps <= Script.maxOps else { throw ScriptError.operationsLimitExceeded }

        // The key count, the keys and the signature count.
        guard stack.count >= n + 2 else { throw ScriptError.missingMultisigArgument }
        guard let m = Int(exactly: try ScriptNumber(stack[stack.count - n - 2], minimal: minimal).value) else {
            throw ScriptError.invalidSignatureCount
        }
        guard m >= 0, m <= n else { throw ScriptError.invalidSignatureCount }

        // Those, the signatures and the dummy element.
        guard stack.count >= n + m + 3 else { throw ScriptError.missingMultisigArgument }
        stack.removeLast()
        let pubkeys = Array(stack.suffix(n).reversed())
        stack.removeLast(n + 1)
        let sigs = Array(stack.suffix(m).reversed())
        stack.removeLast(m)
        return (pubkeys, sigs)
    }

    private func checkSigECDSA(_ sig: [UInt8], _ pubkeyData: [UInt8], scriptCode: [UInt8]) throws(ScriptError) -> Bool {
        // Check public key
        if config.contains(.strictEncoding) {
            // Bitcoin Core's IsCompressedOrUncompressedPubKey rejects hybrid encodings (0x06/0x07) under
            // STRICTENC, though parsing them like uncompressed keys is fine for consensus.
            if pubkeyData.count == PublicKey.uncompressedLength,
                pubkeyData.first! == 0x06 || pubkeyData.first! == 0x07
            {
                throw ScriptError.invalidPublicKeyEncoding
            }
            guard PublicKey(pubkeyData, skipCheck: true) != nil else {
                throw ScriptError.invalidPublicKeyEncoding
            }
        }
        // Only compressed keys are accepted in segwit
        if sigVersion == .witnessV0 && config.contains(.witnessCompressedPubkey) {
            guard PublicKey(compressed: pubkeyData, skipCheck: true) != nil else {
                throw ScriptError.invalidPublicKeyEncoding
            }
        }

        // Check signature
        // Empty signature. Not strictly DER encoded, but allowed to provide a
        // compact way to provide an invalid signature for use with CHECK(MULTI)SIG
        //
        // As in Bitcoin Core, strict DER is checked on the raw bytes, before parsing: a signature that isn't DER at
        // all is an encoding error under these flags, not an invalid signature.
        if !sig.isEmpty, config.contains(.strictDER) || config.contains(.lowS) || config.contains(.strictEncoding) {
            guard ECDSASignature.isStrictDER(sig.span.extracting(0..<(sig.count - 1))) else {
                throw ScriptError.invalidSignatureEncoding
            }
        }

        // A signature that doesn't parse, even as lax DER, is invalid.
        guard let extendedSig = ECDSASignature.Extended(sig, skipCheck: true) else {
            return false
        }
        if config.contains(.lowS) && !extendedSig.signature.isLowS {
            throw ScriptError.nonLowSSignature
        }

        let sighashType = extendedSig.sighashType

        if config.contains(.strictEncoding) && !sighashType.isDefined {
            throw ScriptError.undefinedSighashType
        }

        // Only a runtime that `Script.run` set up without previous outputs lacks the one a segwit signature hashes.
        guard sigVersion == .base || prevouts.indices.contains(input) else { throw ScriptError.prevoutsMismatch }
        let sighash: [UInt8] =
            if sigVersion == .base {
                SignatureHash(unchecked: tx, input: input, sighashType: sighashType, scriptCode: scriptCode).data
            } else {
                SignatureHash.Segwit(
                    unchecked: tx, input: input, sighashType: sighashType, scriptCode: scriptCode, prevout: prevout
                ).data
            }
        if let pubkeyObj = PublicKey(pubkeyData) {
            return pubkeyObj.isValidSignature(extendedSig.signature, forHash: sighash)
        }
        return false
    }

    private mutating func checkSigSchnorr(_ sig: [UInt8], _ pubkey: [UInt8]) throws(ScriptError) -> Bool {
        // A tapscript runs with its leaf hash, and its signatures hash every previous output.
        guard let tapLeafHash, let keyVersion else { throw ScriptError.invalidTapscriptControlBlock }

        if !sig.isEmpty { try checkSigopBudget() }

        // If the public key size is zero, the script MUST fail and terminate immediately.
        guard !pubkey.isEmpty else { throw ScriptError.emptyPublicKey }

        // If the public key size is 32 bytes, it is considered to be a public key as described in BIP340.
        // Decide this by size alone: a 32-byte key that isn't on the curve is still this type, and fails verification
        // below. Taken as an unknown type, its signature would be considered valid, unlike in Bitcoin Core.
        if pubkey.count == PublicKey.xOnlyLength, !sig.isEmpty {
            let ext = TapscriptExtension(
                tapLeafHash: tapLeafHash, keyVersion: keyVersion, codesepPos: codeSeparatorPosition)
            let extendedSig = try SchnorrSignature.Extended(sig)
            // SIGHASH_SINGLE without a corresponding output has no signature hash (BIP341).
            if let type = extendedSig.sighashType, type.isSingle, input >= tx.outs.count {
                throw ScriptError.invalidSchnorrSighashType
            }
            guard prevouts.count == tx.ins.count else { throw ScriptError.prevoutsMismatch }
            let sighash = SignatureHash.Taproot(
                tx: tx, input: input, sighashType: extendedSig.sighashType, prevouts: prevouts, tapscriptExtension: ext,
                sighashCache: &sighashCache
            ).data

            // Validation failure in this case immediately terminates script execution with failure.
            // As in Bitcoin Core, a key that isn't on the curve is checked last, and fails like a bad signature.
            guard let pubkeyObj = PublicKey(xOnly: pubkey),
                pubkeyObj.isValidSignature(extendedSig.signature, forHash: sighash)
            else {
                throw ScriptError.invalidSchnorrSignature
            }
        } else if !sig.isEmpty {
            // If the public key size is not zero and not 32 bytes, the public key is of an unknown public key type and no actual signature verification is applied. During script execution of signature opcodes they behave exactly as known public key types except that signature validation is considered to be successful.
            if config.contains(.discourageUpgradablePubkeyType) {
                throw ScriptError.disallowsPublicKeyType
            }
        }
        return !sig.isEmpty
    }
}
