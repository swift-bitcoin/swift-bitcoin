import BitcoinCrypto
import Crypto

extension SignatureMessage {
    /// BIP143: SegWit v0 signature message (sigMsg).
    struct Segwit: Equatable, Sendable {
        private init() { fatalError() }

        let data: [UInt8]
    }
}

extension SignatureMessage.Segwit {
    init(
        tx: Transaction, input inputIndex: Int, sighashType: SighashType, scriptCode: [UInt8],
        prevout: TransactionOutput
    ) {
        let amount = prevout.value
        //If the ANYONECANPAY flag is not set, hashPrevouts is the double SHA256 of the serialization of all input outpoints;
        // Otherwise, hashPrevouts is a uint256 of 0x0000......0000.
        let hashPrevouts: [UInt8]
        if sighashType.hasAnyCanPay {
            hashPrevouts = [UInt8](repeating: 0, count: SHA256d.Digest.byteCount)
        } else {
            var hasher = SHA256d()
            for input in tx.ins {
                hasher.update(bytes: input.outpoint.data.span.bytes)
            }
            hashPrevouts = Array(hasher.finalize())
        }

        // If none of the ANYONECANPAY, SINGLE, NONE sighash type is set, hashSequence is the double SHA256 of the serialization of nSequence of all inputs;
        // Otherwise, hashSequence is a uint256 of 0x0000......0000.
        let hashSequence: [UInt8]
        if !sighashType.hasAnyCanPay && !sighashType.isSingle && !sighashType.isNone {
            var hasher = SHA256d()
            for input in tx.ins {
                hasher.update(bytes: input.sequence.data.span.bytes)
            }
            hashSequence = Array(hasher.finalize())
        } else {
            hashSequence = [UInt8](repeating: 0, count: SHA256d.Digest.byteCount)
        }

        // If the sighash type is neither SINGLE nor NONE, hashOutputs is the double SHA256 of the serialization of all output amount (8-byte little endian) with scriptPubKey (serialized as scripts inside CTxOuts);
        // If sighash type is SINGLE and the input index is smaller than the number of outputs, hashOutputs is the double SHA256 of the output amount with scriptPubKey of the same index as the input;
        // Otherwise, hashOutputs is a uint256 of 0x0000......0000.[7]
        let hashOuts: [UInt8]
        if !sighashType.isSingle && !sighashType.isNone {
            var hasher = SHA256d()
            for out in tx.outs {
                hasher.update(bytes: out.data.span.bytes)
            }
            hashOuts = Array(hasher.finalize())
        } else if sighashType.isSingle && inputIndex < tx.outs.count {
            var hasher = SHA256d()
            hasher.update(bytes: tx.outs[inputIndex].data.span.bytes)
            hashOuts = Array(hasher.finalize())
        } else {
            hashOuts = [UInt8](repeating: 0, count: SHA256d.Digest.byteCount)
        }

        let outpointData = tx.ins[inputIndex].outpoint.data
        let sequenceData = tx.ins[inputIndex].sequence.data

        var data = [UInt8]()
        data.reserveCapacity(
            tx.version.binarySize + hashPrevouts.count + hashSequence.count + outpointData.count
                + VarInt(scriptCode.count).binarySize + scriptCode.count + 8 + sequenceData.count
                + hashOuts.count + tx.locktime.binarySize + 4
        )
        data.append(contentsOf: tx.version.data)
        data.append(contentsOf: hashPrevouts)
        data.append(contentsOf: hashSequence)
        data.append(contentsOf: outpointData)
        data.append(contentsOf: VarInt(scriptCode.count).data)
        data.append(contentsOf: scriptCode)
        var amountLE = amount.rawValue.littleEndian
        withUnsafeBytes(of: &amountLE) { unsafe data.append(contentsOf: $0) }
        data.append(contentsOf: sequenceData)
        data.append(contentsOf: hashOuts)
        data.append(contentsOf: tx.locktime.data)
        data.append(contentsOf: sighashType.data(binaryFormat: .fullLength))
        self.data = data
    }
}
