public import struct BitcoinBase.Transaction

/// Issue checking transaction in the context of the blockchain or verifying its scripts.
public enum TransactionValidationError: Error, Equatable {
    /// Attempt to add a coinbase transaction to the mempool
    case coinbaseTransaction

    /// The transaction breaks a relay policy rule.
    case nonStandardTransaction(PolicyViolation)

    /// A witness breaks a relay policy rule.
    case nonStandardWitness(PolicyViolation)

    /// The way an input spends its previous output breaks a relay policy rule.
    case nonStandardPrevouts(PolicyViolation)

    /// The transaction, without its witnesses, is smaller than ``BitcoinBase/Transaction/minStandardNonWitnessSize``
    /// (CVE-2017-12842).
    case smallTransactionSize

    /// Transaction sanity check failure.
    case transactionCheckError(Transaction.ValidationError)

    /// The transaction's outputs are already in the UTXO set: it's confirmed.
    case transactionAlreadyKnown

    /// An input's previous output is spent or not known yet.
    case inputsMissingOrSpent

    /// Transaction is non-final.
    case nonFinalTransaction

    /// The mempool already has the transaction.
    case transactionAlreadyInMempool

    /// The mempool already has a transaction with the same identifier but a different witness.
    case transactionSameNonWitnessDataInMempool

    /// Script verification error.
    case scriptError

    /// The transaction's signature operations cost more than ``BitcoinBase/Transaction/maxStandardSigopsCost``.
    case tooManySigops

    /// The fee is below the minimum relay fee rate for the transaction's virtual size, sigops counted (Bitcoin Core's
    /// "min relay fee not met").
    ///
    /// See ``BlockchainService/Config/minRelayFeeRate``.
    case feeTooLow

    // Contextual Block Check

    /// The coinbase input's script doesn't start with the block's height (BIP34).
    case badHeightInCoinbase

    /// The block weighs more than ``BitcoinBase/Block/maxWeight``.
    case badBlockWeight

    /// The coinbase input's witness isn't a single 32-byte nonce (BIP141).
    case badWitnessNonceSize

    /// The coinbase's witness commitment doesn't match the block's transactions (BIP141).
    case badWitnessMerkleMatch

    /// A transaction has a witness but the block doesn't commit to witnesses.
    case unexpectedWitness

    /// The UTXO set couldn't be read.
    case storageFailure
}
