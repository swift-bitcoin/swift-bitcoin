import BitcoinBase

#if Server
    import struct _NIOFileSystem.FilePath
#endif

/// Coins index, also known as chain state.
///
/// A list of unspent outputs (coins) indexed by outpoint (transaction ID plus offset). Provably unspendable outputs, such as data carriers (`OP_RETURN`), are never added.
protocol CoinIndex: Sendable {
    #if Server
        var path: FilePath? { get async }
    #endif

    var coins: [Outpoint: UnspentOutput] { get async }
    func get(_ outpoint: Outpoint) async throws(CoinsError) -> UnspentOutput?

    /// Removes spent coins and adds new unspent ones.
    /// - Parameters:
    ///   - remove: A list of outpoints to remove.
    ///   - add: A map of outpoints to coins.
    /// - Returns: A list of removed coins with "holes" which are the coins that could not be removed because they were not found.
    @discardableResult mutating func update(remove: [Outpoint], add: [Outpoint: UnspentOutput]) async throws(CoinsError)
        -> [UnspentOutput?]
}

extension CoinIndex {
    #if Server
        var path: FilePath? { nil }
    #endif
}

extension UnspentOutput {
    /// Whether the coin is provably unspendable and can therefore be left out of the index.
    ///
    /// Analog to Bitcoin Core's `CCoinsViewCache::AddCoin()` which skips coins whose script `IsUnspendable()`.
    var isUnspendable: Bool { out.script.isUnspendable }
}

enum CoinsError: Error {
    /// When trying to remove spent coins, no unspent output was found for at least on of the provided outpoints.
    case spentCoinNotFound
    case databaseError(any Error)
}
