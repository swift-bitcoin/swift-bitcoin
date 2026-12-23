import BitcoinCrypto
import Crypto

/// Aka `sigMsg`. See https://en.bitcoin.it/wiki/OP_CHECKSIG
public struct SignatureHash: Equatable, Sendable {
    /// An error that prevents computing a signature hash.
    public enum Error: Swift.Error, Equatable, Sendable {
        /// The transaction has no input at the given index.
        case inputOutOfRange
        /// The previous outputs don't match the transaction's inputs one to one.
        case prevoutsMismatch
        /// A segwit signature hash needs a script code, which only a P2WPKH previous output implies.
        case missingScriptCode
        /// `SIGHASH_SINGLE` signs the output at the input's index, and there's none (BIP341).
        case noOutputForSingle
    }

    /// The legacy signature hash of an input.
    ///
    /// - Parameters:
    ///   - tx: The transaction to sign.
    ///   - input: The index of the input to sign.
    ///   - sighashType: Which parts of the transaction the signature commits to.
    ///   - scriptCode: The serialized script being run: the previous output's script, or for P2SH the redeem script.
    /// - Throws: ``Error/inputOutOfRange`` unless the transaction has an input at `input`.
    public init(tx: Transaction, input: Int, sighashType: SighashType, scriptCode: [UInt8]) throws(Error) {
        guard tx.ins.indices.contains(input) else { throw .inputOutOfRange }
        self.init(unchecked: tx, input: input, sighashType: sighashType, scriptCode: scriptCode)
    }

    init(unchecked tx: Transaction, input: Int, sighashType: SighashType, scriptCode: [UInt8]) {
        if sighashType.isSingle && input >= tx.outs.count {
            // Note: The transaction that uses SIGHASH_SINGLE type of signature should not have more inputs than outputs. However if it does (because of the pre-existing implementation), it shall not be rejected, but instead for every "illegal" input (meaning: an input that has an index bigger than the maximum output index) the node should still verify it, though assuming the hash of 0000000000000000000000000000000000000000000000000000000000000001
            //
            // From [https://en.bitcoin.it/wiki/BIP_0143]:
            // In the original algorithm, a uint256 of 0x0000......0001 is committed if the input index for a SINGLE signature is greater than or equal to the number of outputs.
            data = [0x01] + [UInt8](repeating: 0, count: 31)
            return
        }
        let message = SignatureMessage(
            tx: tx, input: input, sighashType: sighashType, scriptCode: scriptCode /* ?? prevout.script.data*/)
        data = [UInt8](SHA256d.hash(data: message.data))
    }

    public let data: [UInt8]
}
