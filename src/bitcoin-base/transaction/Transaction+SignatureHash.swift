import BitcoinCrypto


/// Signature hashes: the 32-byte digests a signature in an input signs.
extension Transaction {
    /// An error that prevents computing a signature hash.
    public enum SignatureHashError: Error, Equatable, Sendable {
        /// The transaction has no input at the given index.
        case inputOutOfRange

        /// The previous outputs don't match the transaction's inputs one to one.
        case prevoutsMismatch

        /// A segwit signature hash needs a script code, which only a P2WPKH previous output implies.
        case missingScriptCode

        /// `SIGHASH_SINGLE` signs the output at the input's index, and there's none (BIP341).
        case noOutputForSingle
    }

    /// The hash that a signature for a legacy (pre-segwit) input signs.
    ///
    /// - Parameters:
    ///   - input: The index of the input to sign.
    ///   - sighashType: Which parts of the transaction the signature commits to.
    ///   - scriptCode: The script being run: the previous output's script, or for P2SH the redeem script.
    /// - Throws: ``SignatureHashError/inputOutOfRange`` unless the transaction has an input at `input`.
    public func legacySignatureHash(
        input: Int, sighashType: SighashType, scriptCode: Script
    ) throws(SignatureHashError) -> [UInt8] {
        try SignatureHash(tx: self, input: input, sighashType: sighashType, scriptCode: scriptCode.data).data
    }

    /// The hash that a signature for a segwit version 0 input signs (BIP143).
    ///
    /// - Parameters:
    ///   - input: The index of the input to sign.
    ///   - sighashType: Which parts of the transaction the signature commits to.
    ///   - scriptCode: The witness script, or `nil` for a P2WPKH previous output, whose script code is implied.
    ///   - prevout: The output the input spends, whose amount the signature commits to.
    /// - Throws: ``SignatureHashError/inputOutOfRange`` unless the transaction has an input at `input`, and
    ///   ``SignatureHashError/missingScriptCode`` for a `nil` script code when `prevout` isn't P2WPKH.
    public func segwitSignatureHash(
        input: Int, sighashType: SighashType, scriptCode: Script? = nil, prevout: TransactionOutput
    ) throws(SignatureHashError) -> [UInt8] {
        try SignatureHash.Segwit(
            tx: self, input: input, sighashType: sighashType, scriptCode: scriptCode?.data, prevout: prevout
        ).data
    }

    /// The hash that a signature for a taproot input signs, by key path or, with `tapscriptExtension`, by script
    /// path (BIP341, BIP342).
    ///
    /// - Parameters:
    ///   - input: The index of the input to sign.
    ///   - sighashType: Which parts of the transaction the signature commits to, or `nil` for `SIGHASH_DEFAULT`.
    ///   - prevouts: The outputs the transaction spends, one per input, whose amounts and scripts the signature
    ///     commits to.
    ///   - tapscriptExtension: For a script path spend, the leaf and code separator position the signature commits
    ///     to; `nil` for a key path spend.
    /// - Throws: ``SignatureHashError/inputOutOfRange`` unless the transaction has an input at `input`,
    ///   ``SignatureHashError/prevoutsMismatch`` unless there's one previous output per input, and
    ///   ``SignatureHashError/noOutputForSingle`` for `SIGHASH_SINGLE` without an output at `input`.
    public func taprootSignatureHash(
        input: Int, sighashType: SighashType? = nil, prevouts: [TransactionOutput],
        tapscriptExtension: TapscriptExtension? = nil
    ) throws(SignatureHashError) -> [UInt8] {
        try SignatureHash.Taproot(
            tx: self, input: input, sighashType: sighashType, prevouts: prevouts,
            tapscriptExtension: tapscriptExtension
        ).data
    }
}
