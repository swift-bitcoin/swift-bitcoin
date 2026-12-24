import BitcoinCrypto
import Crypto

extension SignatureHash {
    /// BIP143
    package struct Segwit: Equatable, Sendable {
        private init() { fatalError() }

        package let data: [UInt8]
    }
}

extension SignatureHash.Segwit {
    /// The BIP143 signature hash of a segwit version 0 input.
    ///
    /// - Parameters:
    ///   - tx: The transaction to sign.
    ///   - input: The index of the input to sign.
    ///   - sighashType: Which parts of the transaction the signature commits to.
    ///   - scriptCode: The serialized witness script, or `nil` for a P2WPKH previous output, whose script code is
    ///     implied.
    ///   - prevout: The output the input spends, whose amount the signature commits to.
    /// - Throws: ``Transaction/SignatureHashError/inputOutOfRange`` unless the transaction has an input at `input`, and
    ///   ``Transaction/SignatureHashError/missingScriptCode`` for a `nil` script code when `prevout` isn't P2WPKH.
    package init(
        tx: Transaction, input: Int, sighashType: SighashType, scriptCode: [UInt8]?, prevout: TransactionOutput
    ) throws(SignatureHash.Error) {
        guard tx.ins.indices.contains(input) else { throw .inputOutOfRange }
        let code: [UInt8]
        if let scriptCode {
            code = scriptCode
        } else if prevout.script.isSegwit, prevout.script.witnessVersion == 0,
            prevout.script.witnessProgram.count == Hash160.Digest.byteCount
        {
            code = Script.segwitPKHScriptCode(prevout.script.witnessProgram).data
        } else {
            throw .missingScriptCode
        }
        self.init(unchecked: tx, input: input, sighashType: sighashType, scriptCode: code, prevout: prevout)
    }

    init(
        unchecked tx: Transaction, input: Int, sighashType: SighashType, scriptCode: [UInt8], prevout: TransactionOutput
    ) {
        let message = SignatureMessage.Segwit(
            tx: tx, input: input, sighashType: sighashType, scriptCode: scriptCode, prevout: prevout)
        data = [UInt8](SHA256d.hash(data: message.data))
    }
}
