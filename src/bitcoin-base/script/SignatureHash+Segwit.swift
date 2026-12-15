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
    public init(tx: Transaction, input: Int, sighashType: SighashType, scriptCode: [UInt8]?, prevout: TransactionOutput)
    {
        precondition(
            scriptCode != nil
                || (prevout.script.isSegwit && prevout.script.witnessProgram.count == Hash160.Digest.byteCount))
        let scriptCode = scriptCode ?? Script.segwitPKHScriptCode(prevout.script.witnessProgram).data

        let message = SignatureMessage.Segwit(
            tx: tx, input: input, sighashType: sighashType, scriptCode: scriptCode, prevout: prevout)
        data = [UInt8](SHA256d.hash(data: message.data))
    }
}
