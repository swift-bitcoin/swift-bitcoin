public import BitcoinBase

/// Fee information the mempool keeps for each transaction it holds.
///
/// Analog to the fee and size fields of Bitcoin Core's `CTxMemPoolEntry`.
public struct MempoolEntry: Sendable, Equatable {
    /// The fee the transaction pays: the value of its inputs minus the value of its outputs.
    public let fee: Amount

    /// The transaction's virtual size for policy, as given by
    /// ``BitcoinBase/Transaction/virtualSize(sigopCost:)``.
    ///
    /// Analog to Bitcoin Core's `CTxMemPoolEntry::GetTxSize()`.
    public let virtualSize: Int
}
