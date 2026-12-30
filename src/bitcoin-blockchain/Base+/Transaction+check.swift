public import BitcoinBase
import BitcoinCrypto
import Crypto
import Foundation

/// Transaction checking.
extension Transaction {
    /// An error while checking a bitcoin transaction.
    public enum ValidationError: Error, Equatable {
        /// The transaction has no inputs.
        case missingInputs

        /// The transaction has no outputs.
        case missingOutputs

        /// The transaction, without its witnesses, weighs more than a block may.
        case oversized

        /// An output's amount is negative.
        case negativeOutput

        /// An output's amount is more than all the bitcoin there will ever be.
        case outputTooLarge

        /// The outputs' total amount is more than all the bitcoin there will ever be.
        case totalOutputsTooLarge

        /// Two inputs spend the same outpoint.
        case duplicateInput

        /// A coinbase input's script isn't between 2 and 100 bytes long.
        case coinbaseLengthOutOfRange

        /// An input of a transaction that isn't a coinbase spends the coinbase outpoint.
        case missingOutpoint

        /// An input's previous output isn't in the UTXO set.
        case inputMissingOrSpent

        /// An input spends a coinbase output before ``ConsensusParams/coinbaseMaturity`` confirmations.
        case prematureCoinbaseSpend

        /// An input's amount, or the inputs' running total, is out of the money range.
        case inputValueOutOfRange

        /// The inputs' total amount is less than the outputs'.
        case inputsValueBelowOutput

        /// The fee is out of the money range.
        case feeOutOfRange
    }

    /// Runs basic checks that don't depend on any context.
    ///
    /// This function is called when checking a block and it's consensus critical. Also called when performing mempool pre-checks.
    ///
    /// Analog to Bitcoin Core's `CheckTransaction()`.
    func check() throws(ValidationError) {
        // Basic checks that don't depend on any context
        guard !ins.isEmpty else {
            throw .missingInputs
        }
        guard !outs.isEmpty else {
            throw .missingOutputs
        }

        // Size limits (this doesn't take the witness into account, as that hasn't been checked for malleability)
        let recalculatedWeight = binarySize(format: .noWitness) * Transaction.witnessScaleFactor
        // assert(recalculatedWeight == weight)
        guard recalculatedWeight <= Block.maxWeight else {
            throw .oversized
        }

        // Check for negative or overflow output values (see CVE-2010-5139)
        var valueOut: Amount = 0
        for out in outs {
            guard out.value >= 0 else {
                throw .negativeOutput
            }
            guard out.value <= Amount.maxMoney else {
                throw .outputTooLarge
            }
            valueOut += out.value
            guard valueOut.isInMoneyRange else {
                throw .totalOutputsTooLarge
            }
        }

        // Check for duplicate inputs (see CVE-2018-17144)
        // While Consensus::CheckTxIns does check if all inputs of a tx are available, and UpdateCoins marks all inputs of a tx as spent, it does not check if the tx has duplicate ins.
        // Failure to run this check will result in either a crash or an inflation bug, depending on the implementation of the underlying coins database.
        var outpoints = Set<Outpoint>()
        for txIn in ins {
            guard outpoints.insert(txIn.outpoint).inserted else {
                throw .duplicateInput
            }
        }

        if !isCoinbase {
            for input in ins {
                if input.outpoint == Outpoint.coinbase {
                }
            }
        }
        if isCoinbase {
            guard ins[0].script.binarySize >= 2 && ins[0].script.binarySize <= 100 else {
                throw .coinbaseLengthOutOfRange
            }
        } else {
            for txIn in ins {
                guard txIn.outpoint != Outpoint.coinbase else {
                    throw .missingOutpoint
                }
            }
        }
    }

    /// Check whether all inputs of this transaction are valid (no double spends and amounts).
    ///
    /// This function is called when checking a block and it's consensus critical. Also called when performing mempool pre-checks. Must be called after ``check()``.
    ///
    /// Analog to Bitcoin Core's `Consensus::CheckTxInputs()`.
    ///
    /// This does not modify the UTXO set. This does not check scripts and sigs.
    ///
    /// Precondition: must not be called on a coinbase transaction.
    func checkInputs(spendHeight: Int, coinbaseMaturity: Int, coins: [UnspentOutput]) async throws(ValidationError)
        -> Amount
    {
        // bool Consensus::CheckTxInputs(const CTransaction& tx, TxValidationState& state, const CCoinsViewCache& inputs, int nSpendHeight, CAmount& txfee)

        precondition(!isCoinbase)

        let valueIn: Amount
        var valueInAcc = Amount(0)

        for coin in coins {
            guard !coin.isCoinbase || spendHeight - coin.height >= coinbaseMaturity else {
                throw .prematureCoinbaseSpend
            }
            valueInAcc += coin.out.value
            guard coin.out.value.isInMoneyRange else {
                throw .inputValueOutOfRange
            }
            guard valueInAcc.isInMoneyRange else {
                throw .inputValueOutOfRange
            }
        }
        valueIn = valueInAcc

        // This is guaranteed by calling Transaction.check() before this function.
        precondition(valueOut.isInMoneyRange)

        guard valueIn >= valueOut else {
            throw .inputsValueBelowOutput
        }

        let fee = valueIn - valueOut
        guard fee.isInMoneyRange else {
            throw .feeOutOfRange
        }

        return fee
    }

    /// Analog to Bitcoin Core's `IsStandardTx()`.
    ///
    /// - Parameters:
    ///   - maxDatacarrierBytes: Total OP_RETURN script bytes permitted; zero disables data carriers.
    ///   - permitBareMultisig: Whether bare multisig outputs are standard.
    ///   - dustRelayFeerate: The fee rate below whose cost to spend an output is dust.
    func isStandard(maxDatacarrierBytes: Int, permitBareMultisig: Bool, dustRelayFeerate: FeeRate)
        throws(PolicyViolation)
    {
        guard version >= Transaction.Version.minStandard && version <= Transaction.Version.maxStandard else {
            throw .transactionVersion
        }

        // Extremely large transactions with lots of inputs can cost the network almost as much to process as they cost the sender in fees, because computing signature hashes is O(ninputs*txsize). Limiting transactions to MAX_STANDARD_TX_WEIGHT mitigates CPU exhaustion attacks.
        guard weight <= Transaction.maxStandardWeight else {
            // reason = "tx-size"
            throw .transactionSize
        }

        for txIn in ins {
            // Biggest 'standard' txin involving only keys is a 15-of-15 P2SH multisig with compressed keys (remember the MAX_SCRIPT_ELEMENT_SIZE byte limit on redeemScript size). That works out to a (15*(33+1))+3=513 byte redeemScript, 513+1+15*(73+1)+3=1627 bytes of scriptSig, which we round off to 1650(MAX_STANDARD_SCRIPTSIG_SIZE) bytes for some minor future-proofing. That's also enough to spend a 20-of-20 CHECKMULTISIG scriptPubKey, though such a scriptPubKey is not considered standard.
            guard txIn.script.binarySize <= Script.maxStandardInputScriptSize else {
                throw .inputScriptSize
            }
            guard txIn.script.isPushOnly else {
                throw .inputScriptNotPushOnly
            }
        }

        var datacarrierBytesLeft = maxDatacarrierBytes

        for out in outs {
            guard let template = out.script.isStandard() else {
                throw .outputScriptNotStandard
            }

            if template == .nullData {
                let size = out.script.binarySize
                guard size <= datacarrierBytesLeft else {
                    throw .dataCarrierSize
                }
                datacarrierBytesLeft -= size
            } else if case .payToMultisig = template, !permitBareMultisig {
                // reason = "bare-multisig"
                throw .bareMultisig
            }
        }

        // Only MAX_DUST_OUTPUTS_PER_TX dust is permitted (on otherwise valid ephemeral dust)
        if getDust(dustRelayRate: dustRelayFeerate).count > Transaction.maxDustOutputs {
            throw .tooManyDustOutputs
        }
    }

    /// Check if the transaction is over standard P2WSH resources limit: 3600bytes witnessScript size, 80bytes per witness stack element, 100 witness stack elements
    ///
    /// These limits are adequate for multisignatures up to n-of-100 using OP_CHECKSIG, OP_ADD, and OP_EQUAL.
    ///
    /// Also enforce a maximum stack item size limit and no annexes for tapscript spends.
    ///
    /// Called from `BlockchainService/mempoolAcceptPreChecks(:coins)`.
    ///
    /// Analog to Bitcoin Core's `IsWitnessStandard()`.
    func isWitnessStandard(prevouts: [TransactionOutput]) throws(PolicyViolation) {
        //bool IsWitnessStandard(const CTransaction& tx, const CCoinsViewCache& mapInputs)
        if isCoinbase {
            return // Coinbases are skipped
        }
        for (i, txIn) in ins.enumerated() {
            let prev = prevouts[i]
            // We don't care if witness for this input is empty, since it must not be bloated.
            // If the script is invalid without witness, it would be caught sooner or later during validation.
            if txIn.witness.stack.isEmpty {
                continue
            }
            // get the scriptPubKey corresponding to this input:
            var prevScript = prev.script

            // witness stuffing detected
            if prevScript.isPayToAnchor {
                throw .witnessStuffing
            }

            var p2sh = false
            if prevScript.isPayToScriptHash {
                // If the scriptPubKey is P2SH, we try to extract the redeemScript casually by converting the scriptSig into a stack. We do not check IsPushOnly nor compare the hash as these will be done later anyway.
                // If the check fails at this stage, we know that this txid must be a bad one.
                var runtime = ScriptRuntime([], tx: self, input: i, prevouts: prevouts)
                do {
                    try runtime.run(txIn.script, stack: [], sigVersion: .base)
                } catch {
                    throw .p2shScriptFailure
                }
                guard let last = runtime.stack.last else {
                    throw .missingRedeemScript
                }
                guard let newPrevScript = try? Script(last) else {
                    throw .invalidRedeemScript
                }
                prevScript = newPrevScript
                p2sh = true
            }

            // Non-witness program must not be associated with any witness
            guard let (witnessVersion, witnessProgram) = prevScript.witnessVersionProgram else {
                throw .nonWitnessProgram
            }

            // Check P2WSH standard limits

            if witnessVersion == 0 && witnessProgram.count == SHA256.Digest.byteCount {
                let wstack = txIn.witness.stack
                if let last = wstack.last, last.count > Witness.maxP2WSHScriptSize {
                    throw .scriptSizeTooLarge
                }
                let sizeWitnessStack = max(wstack.count - 1, 0) // exclude witnessScript
                if sizeWitnessStack > Witness.maxP2WSHStackItems {
                    throw .tooManyWitnessStackItems
                }
                if sizeWitnessStack > 0 {
                    for j in 0..<sizeWitnessStack {
                        if wstack[j].count > Witness.maxP2WSHStackItemSize {
                            throw .witnessStackItemTooLarge
                        }
                    }
                }
            }

            // Check policy limits for Taproot spends:
            // - MAX_STANDARD_TAPSCRIPT_STACK_ITEM_SIZE limit for stack item size
            // - No annexes
            if witnessVersion == 1 && witnessProgram.count == PublicKey.xOnlyLength && !p2sh {
                // Taproot spend (non-P2SH-wrapped, version 1, witness program size 32; see BIP 341)
                var stack = txIn.witness.stack

                // Handle optional annex (last element starting with 0x50)
                if stack.count >= 2, let last = stack.last, let firstByte = last.first, firstByte == Witness.annexTag {
                    // stack.removeLast()
                    // Annexes are nonstandard as long as no semantics are defined for them.
                    throw .nonStandardTaprootAnnex
                }

                if stack.count >= 2 {
                    // Script path spend (2 or more stack elements after removing optional annex)
                    let controlBlock = stack.removeLast()
                    _ = stack.removeLast() // ignore script
                    if controlBlock.isEmpty { throw .emptyTaprootControlBlock } // Empty control block is invalid

                    if let first = controlBlock.first, (first & Witness.taprootLeafMask) == Witness.taprootLeafTapscript
                    {
                        // Leaf version 0xc0 (aka Tapscript, see BIP 342)
                        for item in stack {
                            if item.count > Witness.maxTapscriptStackItemSize {
                                throw .tapscriptStackItemTooLarge
                            }
                        }
                    }
                } else if stack.count == 1 {
                    // Key path spend (1 stack element after removing optional annex)
                    // (no policy rules apply)
                } else {
                    // 0 stack elements; this is already invalid by consensus rules
                    throw .emptyWitnessStack
                }
            }
        }
    }

    /// Check transaction inputs.
    ///
    /// This does three things:
    ///  * Prevents mempool acceptance of spends of future
    ///    segwit versions we don't know how to validate
    ///  * Mitigates a potential denial-of-service attack with
    ///    P2SH scripts with a crazy number of expensive
    ///    CHECKSIG/CHECKMULTISIG operations.
    ///  * Prevents spends of unknown/irregular scriptPubKeys,
    ///    which mitigates potential denial-of-service attacks
    ///    involving expensive scripts and helps reserve them
    ///    as potential new upgrade hooks.
    ///
    /// Note that only the non-witness portion of the transaction is checked here.
    ///
    /// We also check the total number of non-witness sigops across the whole transaction, as per BIP54.
    func validateInputsStandardness(prevouts: [TransactionOutput]) throws(PolicyViolation) {
        // TxValidationState ValidateInputsStandardness(const CTransaction& tx, const CCoinsViewCache& mapInputs)

        if isCoinbase {
            return // Coinbases don't use vin normally
        }

        guard checkSigopsBIP54(prevouts: prevouts) else {
            // "bad-txns-nonstandard-inputs", "non-witness sigops exceed bip54 limit"
            throw .sigopsLimitExceeded
        }

        for (i, txIn) in ins.enumerated() {
            let prev = prevouts[i]
            switch prev.script.outputTemplate {
            case .nonStandard:
                // "bad-txns-nonstandard-inputs", strprintf("input %u script unknown", i)
                throw .prevoutNonStandardOutputScript
            case .witnessUnknown:
                // WITNESS_UNKNOWN failures are typically also caught with a policy flag in the script interpreter, but it can be helpful to catch this type of NONSTANDARD transaction earlier in transaction validation.
                // "bad-txns-nonstandard-inputs", strprintf("input %u witness program is undefined", i)
                throw .prevoutWitnessProgramUndefined
            case .payToScriptHash:
                var runtime = ScriptRuntime([], tx: self, input: i, prevouts: prevouts)
                do {
                    try runtime.run(txIn.script, stack: [], sigVersion: .base)
                } catch {
                    throw .prevoutP2SHScriptFailure
                }
                guard let last = runtime.stack.last else {
                    throw .prevoutMissingRedeemScript
                }
                guard let subsSript = try? Script(last) else {
                    throw .prevoutInvalidRedeemScript
                }
                let sigops = subsSript.sigopCount(accurate: true)
                if sigops > Script.maxP2SHSigops {
                    // "bad-txns-nonstandard-inputs", strprintf("p2sh redeemscript sigops exceed limit (input %u: %u > %u)", i, sigop_count, MAX_P2SH_SIGOPS)
                    throw .prevoutRedeemScriptSigopsExceeded
                }
            default: break
            }
        }
    }

    func isFinal(blockHeight: Int, blockTime: Int) -> Bool {
        if locktime == .disabled { return true }

        if let txBlockHeight = locktime.blockHeight, txBlockHeight < blockHeight {
            return true
        }

        if let txBlockTime = locktime.secondsSince1970Value, txBlockTime < Int64(blockTime) {
            return true
        }

        // Even if tx.nLockTime isn't satisfied by nBlockHeight/nBlockTime, a
        // transaction is still considered final if all inputs' nSequence ==
        // SEQUENCE_FINAL (0xffffffff), in which case nLockTime is ignored.
        //
        // Because of this behavior OP_CHECKLOCKTIMEVERIFY/CheckLockTime() will
        // also check that the spending input's nSequence != SEQUENCE_FINAL,
        // ensuring that an unsatisfied nLockTime value will actually cause
        // IsFinalTx() to return false here:
        return ins.allSatisfy { $0.sequence == .final }
    }

    //CAmount GetDustThreshold(const CTxOut& txout, const CFeeRate& dustRelayFeeIn)
    private func getDustThreshold(out: TransactionOutput, dustRelayFeeIn: FeeRate) -> Amount {
        // "Dust" is defined in terms of dustRelayFee, which has units satoshis-per-kilobyte.
        // If you'd pay more in fees than the value of the output to spend something, then we consider it dust.
        // A typical spendable non-segwit txout is 34 bytes big, and will need a CTxIn of at least 148 bytes to spend:
        // so dust is a spendable txout less than 182*dustRelayFee/1000 (in satoshis).
        // 546 satoshis at the default rate of 3000 sat/kvB.
        // A typical spendable segwit P2WPKH txout is 31 bytes big, and will need a CTxIn of at least 67 bytes to spend:
        // so dust is a spendable txout less than 98*dustRelayFee/1000 (in satoshis).
        // 294 satoshis at the default rate of 3000 sat/kvB.
        if out.script.isUnspendable {
            return 0
        }

        var size = out.binarySize // uint64_t nSize{GetSerializeSize(txout)};

        // Note this computation is for spending a Segwit v0 P2WPKH output (a 33 bytes public key + an ECDSA signature). For Segwit v1 Taproot outputs the minimum satisfaction is lower (a single BIP340 signature) but this computation was  kept to not further reduce the dust level.
        // See discussion in https://github.com/bitcoin/bitcoin/pull/22779 for details.
        if out.script.isSegwit { // scriptPubKey.IsWitnessProgram(witnessversion, witnessprogram)) {
            // sum the sizes of the parts of a transaction input with 75% segwit discount applied to the script size.
            size += 32 + 4 + 1 + (107 / Transaction.witnessScaleFactor) + 4
        } else {
            size += 32 + 4 + 1 + 107 + 4 // the 148 mentioned above
        }

        return dustRelayFeeIn.fee(forVirtualSize: size)
    }

    private func isDust(out: TransactionOutput, dustRelayFeeIn: FeeRate) -> Bool {
        // bool IsDust(const CTxOut& txout, const CFeeRate& dustRelayFeeIn)
        out.value < getDustThreshold(out: out, dustRelayFeeIn: dustRelayFeeIn)
    }

    private func getDust(dustRelayRate: FeeRate) -> [Int] {
        // std::vector<uint32_t> GetDust(const CTransaction& tx, CFeeRate dust_relay_rate)
        var dustOutputs = [Int]()
        for (i, out) in outs.enumerated() {
            if isDust(out: out, dustRelayFeeIn: dustRelayRate) {
                dustOutputs.append(i)
            }
        }
        return dustOutputs
    }

    /// Check the total number of non-witness sigops across the whole transaction, as per BIP54.
    private func checkSigopsBIP54(prevouts: [TransactionOutput]) -> Bool {
        assert(!isCoinbase)

        var sigops = 0
        for (i, txIn) in ins.enumerated() {
            let prev = prevouts[i]

            // Unlike the existing block wide sigop limit which counts sigops present in the block itself (including the scriptPubKey which is not executed until spending later), BIP54 counts sigops in the block where they are potentially executed (only).
            // This means sigops in the spent scriptPubKey count toward the limit.
            // `accurate` means correctly accounting sigops for CHECKMULTISIGs(VERIFY) with 16 pubkeys or fewer. This method of accounting was introduced by BIP16, and BIP54 reuses it.
            // The sigopCount() call on the previous scriptPubKey counts both bare and P2SH sigops.
            sigops += txIn.script.sigopCount(accurate: true)
            sigops += prev.script.sigopCount(inputScript: txIn.script)

            guard sigops <= Transaction.maxLegacySigops else {
                return false
            }
        }
        return true
    }

    func legacySigopCount() -> Int {
        // unsigned int GetLegacySigOpCount(const CTransaction& tx)
        var sigops = 0
        for txIn in ins {
            sigops += txIn.script.sigopCount(accurate: false)
        }
        for out in outs {
            sigops += out.script.sigopCount(accurate: false)
        }
        return sigops
    }

    func p2shSigopCount(prevouts: [TransactionOutput]) -> Int {
        //unsigned int GetP2SHSigOpCount(const CTransaction& tx, const CCoinsViewCache& inputs)
        guard !isCoinbase else {
            return 0
        }

        var sigops = 0
        for (i, txIn) in ins.enumerated() {
            // assert(!coin.IsSpent());
            let prevout = prevouts[i]
            if prevout.script.isPayToScriptHash {
                sigops += prevout.script.sigopCount(inputScript: txIn.script)
            }
        }
        return sigops
    }

    func sigopCost(prevouts: [TransactionOutput], options: ScriptConfig) -> Int {
        // int64_t GetTransactionSigOpCost(const CTransaction& tx, const CCoinsViewCache& inputs, script_verify_flags flags)
        var sigops = legacySigopCount() * Self.witnessScaleFactor

        guard !isCoinbase else {
            return sigops
        }

        if options.contains(.payToScriptHash) {
            sigops += p2shSigopCount(prevouts: prevouts) * Self.witnessScaleFactor
        }

        for (i, txIn) in ins.enumerated() {
            // assert(!coin.IsSpent());
            let prevout = prevouts[i]
            sigops += countWitnessSigops(
                inputScript: txIn.script, outputScript: prevout.script,
                witnessStack: txIn.witness.stack /*tx.vin[i].scriptWitness*/, options: options)
        }
        return sigops
    }
}

/// A relay policy rule that a valid transaction breaks, so the mempool doesn't accept it (Bitcoin Core's standardness
/// rules).
public enum PolicyViolation: Swift.Error, Equatable {
    // Transaction.isStandard

    /// The transaction's version isn't a standard one.
    case transactionVersion

    /// The transaction weighs more than ``BitcoinBase/Transaction/maxStandardWeight``.
    case transactionSize

    /// An input script is longer than ``BitcoinBase/Script/maxStandardInputScriptSize``.
    case inputScriptSize

    /// An input script does more than push data.
    case inputScriptNotPushOnly

    /// An output script doesn't match a standard template.
    case outputScriptNotStandard

    /// The `OP_RETURN` outputs' scripts take more than ``BitcoinBase/Script/maxOpReturnRelay`` bytes.
    case dataCarrierSize

    /// An output is a bare multisig, which isn't relayed.
    case bareMultisig

    /// More than ``BitcoinBase/Transaction/maxDustOutputs`` outputs are dust.
    case tooManyDustOutputs

    // Transaction.isWitnessStandard

    /// An input that spends a pay-to-anchor output has a witness.
    case witnessStuffing

    /// A pay-to-script-hash input's script fails to run.
    case p2shScriptFailure

    /// A pay-to-script-hash input's script leaves no redeem script.
    case missingRedeemScript

    /// A pay-to-script-hash input's redeem script doesn't parse.
    case invalidRedeemScript

    /// An input has a witness but its previous output isn't a witness program.
    case nonWitnessProgram

    /// A pay-to-witness-script-hash witness script is longer than ``BitcoinBase/Transaction/Witness/maxP2WSHScriptSize``.
    case scriptSizeTooLarge

    /// A pay-to-witness-script-hash witness has more than ``BitcoinBase/Transaction/Witness/maxP2WSHStackItems`` items.
    case tooManyWitnessStackItems

    /// A pay-to-witness-script-hash witness item is longer than ``BitcoinBase/Transaction/Witness/maxP2WSHStackItemSize``.
    case witnessStackItemTooLarge

    /// A taproot witness has an annex, which isn't relayed yet.
    case nonStandardTaprootAnnex

    /// A taproot script path witness has an empty control block.
    case emptyTaprootControlBlock

    /// A tapscript witness item is longer than ``BitcoinBase/Transaction/Witness/maxTapscriptStackItemSize``.
    case tapscriptStackItemTooLarge

    /// A taproot input's witness is empty.
    case emptyWitnessStack

    // validateInputsStandardness

    /// The inputs' legacy signature operations, the spent output scripts' included, exceed BIP54's limit of
    /// ``BitcoinBase/Transaction/maxLegacySigops``.
    case sigopsLimitExceeded

    /// A previous output's script doesn't match a standard template.
    case prevoutNonStandardOutputScript

    /// A previous output is a witness program of an undefined version.
    case prevoutWitnessProgramUndefined

    /// The input script that spends a pay-to-script-hash previous output fails to run.
    case prevoutP2SHScriptFailure

    /// The input script that spends a pay-to-script-hash previous output leaves no redeem script.
    case prevoutMissingRedeemScript

    /// The redeem script that spends a pay-to-script-hash previous output doesn't parse.
    case prevoutInvalidRedeemScript

    /// The redeem script that spends a pay-to-script-hash previous output has more than
    /// ``BitcoinBase/Script/maxP2SHSigops`` signature operations.
    case prevoutRedeemScriptSigopsExceeded
}

private func witnessSigops(witnessVersion: Int, witnessProgram: [UInt8], witnessStack: [[UInt8]]) -> Int {
    // size_t static WitnessSigOps(int witversion, const std::vector<unsigned char>& witprogram, const CScriptWitness& witness)
    if witnessVersion == 0 {
        // A pay-to-witness-public-key-hash program: a single signature operation.
        if witnessProgram.count == Hash160.Digest.byteCount /* WITNESS_V0_KEYHASH_SIZE */ {
            return 1
        }
        // A pay-to-witness-script-hash program: the witness script's own signature operations.
        if witnessProgram.count == SHA256.Digest.byteCount /* WITNESS_V0_SCRIPTHASH_SIZE */,
            let lastStackElement = witnessStack.last, let subScript = try? Script(lastStackElement)
        {
            return subScript.sigopCount(accurate: true)
        }
        return 0
    }

    // Future flags may be implemented here.
    return 0
}

private func countWitnessSigops(
    inputScript: Script, outputScript: Script, witnessStack: [[UInt8]], options: ScriptConfig
) -> Int {
    // size_t CountWitnessSigOps(const CScript& scriptSig, const CScript& scriptPubKey, const CScriptWitness& witness, script_verify_flags flags)
    guard options.contains(.witness) else {
        return 0
    }
    precondition(options.contains(.payToScriptHash))
    if let (witnessVersion, witnessProgram) = outputScript.witnessVersionProgram {
        return witnessSigops(witnessVersion: witnessVersion, witnessProgram: witnessProgram, witnessStack: witnessStack)
    }

    if outputScript.isPayToScriptHash,
        inputScript.isPushOnly,
        let lastOp = inputScript.ops.last,
        let lastPush = lastOp.pushedData,
        let subScript = try? Script(lastPush),
        let (witnessVersion, witnessProgram) = subScript.witnessVersionProgram
    {
        return witnessSigops(witnessVersion: witnessVersion, witnessProgram: witnessProgram, witnessStack: witnessStack)
    }
    return 0
}
