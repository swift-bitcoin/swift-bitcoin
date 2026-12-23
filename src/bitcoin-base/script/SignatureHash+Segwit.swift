import BitcoinCrypto
import Crypto

extension SignatureHash {
    /// BIP143
    public struct Segwit: Equatable, Sendable {
        private init() { fatalError() }

        public let data: [UInt8]
    }
}

extension SignatureHash.Segwit {
    /// The BIP143 signature hash of a segwit version 0 input.
    ///
    /// - Parameter scriptCode: The script code, or `nil` for a P2WPKH previous output, whose script code is implied.
    /// - Throws: ``SignatureHash/Error/inputOutOfRange`` unless the transaction has an input at `input`, and
    ///   ``SignatureHash/Error/missingScriptCode`` for a `nil` script code when `prevout` isn't P2WPKH.
    public init(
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

    init(unchecked tx: Transaction, input: Int, sighashType: SighashType, scriptCode: [UInt8], prevout: TransactionOutput) {

        let message = SignatureMessage.Segwit(
            tx: tx, input: input, sighashType: sighashType, scriptCode: scriptCode, prevout: prevout)
        data = [UInt8](SHA256d.hash(data: message.data))
    }
}
