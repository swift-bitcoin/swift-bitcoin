import BitcoinCrypto
import Crypto
import Foundation

package import struct BitcoinCrypto.VarInt

extension SignatureMessage {
    /// BIP341: SegWit v1 (Schnorr / TapRoot) signature message (sigMsg). More at https://github.com/bitcoin/bips/blob/master/bip-0341.mediawiki#common-signature-message .
    /// https://github.com/bitcoin/bitcoin/blob/58da1619be7ac13e686cb8bbfc2ab0f836eb3fa5/src/script/interpreter.cpp#L1477
    /// https://bitcoin.stackexchange.com/questions/115328/how-do-you-calculate-a-taproot-sighash
    struct Taproot: Equatable, Sendable {
        private init() { fatalError() }

        let data: [UInt8]
    }
}

extension SignatureMessage.Taproot {
    init(
        tx: Transaction, input inputIndex: Int, sighashType: SighashType?, prevouts: [TransactionOutput],
        tapscriptExtension: TapscriptExtension? = nil, sighashCache: inout Cache
    ) {
        let extFlag = UInt8(tapscriptExtension == nil ? 0 : 1)

        // For testing purposes we reset the hit count on each precomputed hash
        sighashCache.resetHits()

        // (the original witness stack has two or more witness elements, and the first byte of the last element is 0x50)
        let annex = tx.ins[inputIndex].witness.taprootAnnex

        // Epoch:
        // epoch (0).
        let epochData: [UInt8] = [0]

        // Control:
        // hash_type (1).
        let controlData = sighashType.data

        let sighashType = sighashType ?? .all

        precondition(
            !sighashType.isSingle || inputIndex < tx.outs.count,
            "For single hash type, the selected input needs to have a matching out.")

        // Transaction data:
        // nVersion (4): the nVersion of the tx.
        var txData = tx.version.data
        // nLockTime (4): the nLockTime of the tx.
        txData.append(contentsOf: tx.locktime.data)

        //If the hash_type & 0x80 does not equal SIGHASH_ANYONECANPAY:
        if !sighashType.isAnyCanPay {
            // sha_prevouts (32): the SHA256 of the serialization of all input outpoints.
            let shaPrevouts: [UInt8]
            if let cached = sighashCache.shaPrevouts {
                shaPrevouts = cached
                sighashCache.shaPrevoutsHit = true
            } else {
                var hasher = SHA256()
                for input in tx.ins {
                    hasher.update(bytes: input.outpoint.data.span.bytes)
                }
                shaPrevouts = Array(hasher.finalize())
                sighashCache.shaPrevouts = shaPrevouts
            }
            txData.append(contentsOf: shaPrevouts)

            // sha_amounts (32): the SHA256 of the serialization of all spent output amounts.
            let shaAmounts: [UInt8]
            if let cached = sighashCache.shaAmounts {
                shaAmounts = cached
                sighashCache.shaAmountsHit = true
            } else {
                var hasher = SHA256()
                for prevout in prevouts {
                    hasher.update(bytes: prevout.data(binaryFormat: .valueOnly).span.bytes)
                }
                shaAmounts = Array(hasher.finalize())
                sighashCache.shaAmounts = shaAmounts
            }
            txData.append(contentsOf: shaAmounts)

            // sha_scriptpubkeys (32): the SHA256 of all spent outputs' scriptPubKeys, serialized as script inside CTxOut.
            let shaScriptPubKeys: [UInt8]
            if let cached = sighashCache.shaScriptPubKeys {
                shaScriptPubKeys = cached
                sighashCache.shaScriptPubKeysHit = true
            } else {
                var hasher = SHA256()
                for prevout in prevouts {
                    hasher.update(bytes: prevout.script.data(binaryFormat: .prefixed).span.bytes)
                }
                shaScriptPubKeys = Array(hasher.finalize())
                sighashCache.shaScriptPubKeys = shaScriptPubKeys
            }
            txData.append(contentsOf: shaScriptPubKeys)

            // sha_sequences (32): the SHA256 of the serialization of all input nSequence.
            let shaSequences: [UInt8]
            if let cached = sighashCache.shaSequences {
                shaSequences = cached
                sighashCache.shaSequencesHit = true
            } else {
                var hasher = SHA256()
                for input in tx.ins {
                    hasher.update(bytes: input.sequence.data.span.bytes)
                }
                shaSequences = Array(hasher.finalize())
                sighashCache.shaSequences = shaSequences
            }
            txData.append(contentsOf: shaSequences)
        }

        // If hash_type & 3 does not equal SIGHASH_NONE or SIGHASH_SINGLE:
        if !sighashType.isNone && !sighashType.isSingle {
            // sha_outputs (32): the SHA256 of the serialization of all outputs in CTxOut format.
            let shaOuts: [UInt8]
            if let cached = sighashCache.shaOuts {
                shaOuts = cached
                sighashCache.shaOutsHit = true
            } else {
                var hasher = SHA256()
                for out in tx.outs {
                    hasher.update(bytes: out.data.span.bytes)
                }
                shaOuts = Array(hasher.finalize())
                sighashCache.shaOuts = shaOuts
            }
            txData.append(contentsOf: shaOuts)
        }

        // Data about this input:
        // spend_type (1): equal to (ext_flag * 2) + annex_present, where annex_present is 0 if no annex is present, or 1 otherwise
        var inputData: [UInt8] = []
        let spendType = (extFlag * 2) + (annex == nil ? 0 : 1)
        inputData.append(spendType)

        // If hash_type & 0x80 equals SIGHASH_ANYONECANPAY:
        if sighashType.isAnyCanPay {
            // outpoint (36): the COutPoint of this input (32-byte hash + 4-byte little-endian).
            inputData.append(contentsOf: tx.ins[inputIndex].outpoint.data)
            // amount (8): value of the previous output spent by this input.
            inputData.append(contentsOf: prevouts[inputIndex].data(binaryFormat: .valueOnly))
            // scriptPubKey (35): scriptPubKey of the previous output spent by this input, serialized as script inside CTxOut. Its size is always 35 bytes.
            inputData.append(contentsOf: prevouts[inputIndex].script.data(binaryFormat: .prefixed))
            // nSequence (4): nSequence of this input.
            inputData.append(contentsOf: tx.ins[inputIndex].sequence.data)
        } else { // If hash_type & 0x80 does not equal SIGHASH_ANYONECANPAY:
            // input_index (4): index of this input in the transaction input vector. Index of the first input is 0.
            var inputIndexLE = UInt32(inputIndex).littleEndian
            withUnsafeBytes(of: &inputIndexLE) { unsafe inputData.append(contentsOf: $0) }
        }
        // If an annex is present (the lowest bit of spend_type is set):
        if let annex {
            // sha_annex (32): the SHA256 of (compact_size(size of annex) || annex), where annex includes the mandatory 0x50 prefix.
            var hasher = SHA256()
            hasher.update(bytes: VarInt(annex.count).data.span.bytes)
            hasher.update(bytes: annex.span.bytes)
            inputData.append(contentsOf: hasher.finalize())
        }

        // Data about this output:
        // If hash_type & 3 equals SIGHASH_SINGLE:
        var outData: [UInt8] = []
        if sighashType.isSingle {
            //sha_single_output (32): the SHA256 of the corresponding output in CTxOut format.
            var hasher = SHA256()
            hasher.update(bytes: tx.outs[inputIndex].data.span.bytes)
            outData.append(contentsOf: hasher.finalize())
        }

        var data = [UInt8]()
        data.reserveCapacity(epochData.count + controlData.count + txData.count + inputData.count + outData.count)
        data.append(contentsOf: epochData)
        data.append(contentsOf: controlData)
        data.append(contentsOf: txData)
        data.append(contentsOf: inputData)
        data.append(contentsOf: outData)
        self.data = data
    }
}
