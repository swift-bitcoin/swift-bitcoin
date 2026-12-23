import BitcoinCrypto
import Crypto

extension SignatureHash {
    /// BIP341
    public struct Taproot: Equatable, Sendable {
        private init() { fatalError() }

        public let data: [UInt8]
    }
}

extension SignatureHash.Taproot {
    /// The BIP341 signature hash of a taproot input, by key path or, with `tapscriptExtension`, by script path.
    ///
    /// - Parameter sighashType: The signature hash type, or `nil` for `SIGHASH_DEFAULT`.
    /// - Throws: ``SignatureHash/Error/inputOutOfRange`` unless the transaction has an input at `input`,
    ///   ``SignatureHash/Error/prevoutsMismatch`` unless there's one previous output per input, and
    ///   ``SignatureHash/Error/noOutputForSingle`` for `SIGHASH_SINGLE` without an output at `input`.
    public init(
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
