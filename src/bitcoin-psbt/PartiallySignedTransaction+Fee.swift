public import typealias BitcoinBase.Amount
public import struct BitcoinBase.Transaction // Internal

// MARK: Fee

extension PartiallySignedTransaction {
    /// The transaction's fee, in satoshis: what its inputs spend minus what its outputs pay.
    ///
    /// Signers check the fee before they sign, since a PSBT with an input's amount too high would have them pay
    /// more fee than they think:
    ///
    /// ```swift
    /// let fee = try psbt.fee
    /// guard fee <= 10_000 else { return }  // Too much: don't sign.
    /// ```
    ///
    /// Each input's amount is that of the output it spends: the output of its ``Input/previousTransaction``, which
    /// proves the amount, or else its ``Input/witnessPreviousOutput``. A segwit version 0 signature commits to its own
    /// input's amount but not to those of the other inputs, so only previous transactions prove the fee of a
    /// transaction with segwit version 0 inputs. Taproot signatures commit to every input's amount.
    ///
    /// The fee is negative when the outputs pay more than the inputs spend, which no valid transaction does.
    ///
    /// - Throws: ``PartiallySignedTransactionError/missingPreviousOutput`` or
    ///   ``PartiallySignedTransactionError/previousTransactionMissingOutput`` when an input's amount is unknown;
    ///   ``PartiallySignedTransactionError/transactionIDMismatch`` when an input's previous transaction isn't the
    ///   one it spends from; ``PartiallySignedTransactionError/amountOutOfRange`` when an amount, or what the inputs
    ///   or outputs add up to, is negative or more than 21 million bitcoin.
    public var fee: Amount {
        get throws(PartiallySignedTransactionError) {
            var spent = Amount(0)
            for input in ins {
                let amount: Amount
                if let previousTransaction = input.previousTransaction {
                    guard previousTransaction.id == input.outpoint.txID else { throw .transactionIDMismatch }
                    guard input.outpoint.out < previousTransaction.outs.count else {
                        throw .previousTransactionMissingOutput
                    }
                    amount = previousTransaction.outs[input.outpoint.out].value
                } else if let witnessPreviousOutput = input.witnessPreviousOutput {
                    amount = witnessPreviousOutput.value
                } else {
                    throw .missingPreviousOutput
                }
                spent = try Self.add(spent, amount)
            }
            var paid = Amount(0)
            for output in outs { paid = try Self.add(paid, output.value) }
            return spent - paid
        }
    }

    /// The sum of two amounts, each from 0 to 21 million bitcoin, if it's in that range too.
    ///
    /// Checking each sum keeps a total of many amounts from overflowing.
    private static func add(_ total: Amount, _ amount: Amount) throws(PartiallySignedTransactionError) -> Amount {
        let range = 0...Transaction.maxMoney
        guard range.contains(amount), range.contains(total + amount) else { throw .amountOutOfRange }
        return total + amount
    }
}

// MARK: Finalization

extension PartiallySignedTransaction.Input {
    /// Whether the input is final: it has a ``finalScriptSig`` or a ``finalScriptWitness``.
    public var isFinalized: Bool { finalScriptSig != nil || finalScriptWitness != nil }
}

extension PartiallySignedTransaction {
    /// Whether every input is final, so that ``extractTransaction()`` can take out the signed transaction.
    public var isFinalized: Bool { ins.allSatisfy(\.isFinalized) }
}

// MARK: Text

extension PartiallySignedTransaction: CustomStringConvertible {
    /// The PSBT in base64, its text form: the same as ``base64``.
    public var description: String { base64 }
}
