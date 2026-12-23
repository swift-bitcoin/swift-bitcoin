import Foundation

extension ScriptRuntime {
    /// [BIP65](https://github.com/bitcoin/bips/blob/master/bip-0065.mediawiki)
    mutating func opCheckLocktimeVerify() throws(ScriptError) {
        let first = try getUnaryParam(keep: true)
        let locktime64 = try ScriptNumber(first, extendedLength: true, minimal: config.contains(.minimalData)).value

        guard
            first.count < 6,
            locktime64 >= 0,
            locktime64 <= UInt32.max
        else { throw ScriptError.invalidLocktimeArgument }

        let locktime = Transaction.Locktime(unchecked: locktime64)

        if let blockHeight = locktime.blockHeight, let txBlockHeight = tx.locktime.blockHeight {
            if blockHeight > txBlockHeight {
                throw ScriptError.lockTimeHeightEarly
            }
        } else if let seconds = locktime.secondsSince1970, let txSeconds = tx.locktime.secondsSince1970 {
            if seconds > txSeconds {
                throw ScriptError.lockTimeSecondsEarly
            }
        } else {
            throw ScriptError.invalidLocktime
        }

        if tx.ins[input].sequence == .final { throw ScriptError.inputSequenceFinal }
    }

    /// [BIP112](https://github.com/bitcoin/bips/blob/master/bip-0112.mediawiki)
    mutating func opCheckSequenceVerify() throws(ScriptError) {
        let first = try getUnaryParam(keep: true)
        let sequence64 = try ScriptNumber(first, extendedLength: true, minimal: config.contains(.minimalData)).value

        guard
            first.count < 6,
            sequence64 >= 0,
            sequence64 <= Transaction.Input.Sequence.maxCSVArgument
        else { throw ScriptError.invalidSequenceArgument }

        // Up to 5 bytes, so it may not fit an input's sequence field; only its flag and mask bits count (BIP112).
        let sequence = Transaction.Input.Sequence(unchecked: sequence64)
        if sequence.isLocktimeDisabled { return }

        if tx.version == .v1 { throw ScriptError.minimumTxVersionRequired }

        let txSequence = tx.ins[input].sequence
        if txSequence.isLocktimeDisabled { throw ScriptError.sequenceLocktimeDisabled }

        if let locktimeBlocks = sequence.locktimeBlocks, let txLocktimeBlocks = txSequence.locktimeBlocks {
            if locktimeBlocks > txLocktimeBlocks {
                throw ScriptError.sequenceHeightEarly
            }
        } else if let seconds = sequence.locktimeSeconds, let txSeconds = txSequence.locktimeSeconds {
            if seconds > txSeconds {
                throw ScriptError.sequenceSecondsEarly
            }
        } else {
            throw ScriptError.invalidSequence
        }
    }
}
