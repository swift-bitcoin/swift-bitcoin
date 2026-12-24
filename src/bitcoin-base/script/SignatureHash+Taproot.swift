import BitcoinCrypto
import Crypto

extension SignatureHash {
    /// BIP341
    package struct Taproot: Equatable, Sendable {
        private init() { fatalError() }

        package let data: [UInt8]
    }
}

extension SignatureHash.Taproot {
    /// The BIP341 signature hash of a taproot input, by key path or, with `tapscriptExtension`, by script path.
    ///
    /// - Parameters:
    ///   - tx: The transaction to sign.
    ///   - input: The index of the input to sign.
    ///   - sighashType: Which parts of the transaction the signature commits to, or `nil` for `SIGHASH_DEFAULT`.
    ///   - prevouts: The outputs the transaction spends, one per input, whose amounts and scripts the signature
    ///     commits to.
    ///   - tapscriptExtension: For a script path spend, the leaf and code separator position the signature commits
    ///     to; `nil` for a key path spend.
    /// - Throws: ``Transaction/SignatureHashError/inputOutOfRange`` unless the transaction has an input at `input`,
    ///   ``Transaction/SignatureHashError/prevoutsMismatch`` unless there's one previous output per input, and
    ///   ``Transaction/SignatureHashError/noOutputForSingle`` for `SIGHASH_SINGLE` without an output at `input`.
    package init(
        tx: Transaction, input: Int, sighashType: SighashType? = nil, prevouts: [TransactionOutput],
        tapscriptExtension: TapscriptExtension? = nil
    ) throws(SignatureHash.Error) {
        guard tx.ins.indices.contains(input) else { throw .inputOutOfRange }
        guard prevouts.count == tx.ins.count else { throw .prevoutsMismatch }
        if let sighashType, sighashType.isSingle, input >= tx.outs.count { throw .noOutputForSingle }
        var cache = SignatureMessage.Taproot.Cache()
        self.init(
            tx: tx, input: input, sighashType: sighashType, prevouts: prevouts, tapscriptExtension: tapscriptExtension,
            sighashCache: &cache)
    }

    init(
        tx: Transaction, input: Int, sighashType: SighashType?, prevouts: [TransactionOutput],
        tapscriptExtension: TapscriptExtension? = nil, sighashCache: inout SignatureMessage.Taproot.Cache
    ) {
        var hasher = SHA256.Tag.tapSighash.makeHasher()

        let message = SignatureMessage.Taproot(
            tx: tx, input: input, sighashType: sighashType, prevouts: prevouts, tapscriptExtension: tapscriptExtension,
            sighashCache: &sighashCache)

        hasher.update(data: message.data)
        if let tapscriptExtension {
            hasher.update(data: tapscriptExtension.data)
        }
        data = hasher.finalize().map { $0 }
    }
}
