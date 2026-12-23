import Crypto
import Foundation

public import struct BitcoinBase.Script
public import struct BitcoinBase.SighashType
public import struct BitcoinBase.SignatureHash
public import struct BitcoinBase.Transaction
public import struct BitcoinBase.TransactionOutput
public import struct BitcoinCrypto.ECDSASignature
public import struct BitcoinCrypto.Hash160 // Internal
public import struct BitcoinCrypto.SchnorrSignature // Internal
public import struct BitcoinCrypto.SecretKey

/// Why ``TransactionSigner`` couldn't sign an input.
public enum TransactionSignerError: Error, Equatable, Sendable {
    /// The previous output's script isn't one the signer can sign for with the keys and scripts given.
    case unsupportedScript
    /// Only taproot signatures may omit the signature hash type (`SIGHASH_DEFAULT`).
    case missingSighashType
    /// The signature hash couldn't be computed, for instance because there's no input or previous output at the
    /// index.
    case signatureHash(Transaction.SignatureHashError)
}

/// Signs the inputs of a transaction, one at a time, with secret keys.
///
/// The signer handles inputs spending P2PK, P2PKH, P2WPKH, P2SH-P2WPKH and taproot (key path) outputs with a
/// single key, and bare, P2SH, P2WSH and P2SH-P2WSH multisig outputs with several. For anything else, such as
/// Miniscript descriptors or several signers, use a PSBT.
///
/// ```swift
/// var signer = TransactionSigner(tx: spendingTx, prevouts: [fundingTx.outs[0]])
/// let signedTx = try signer.sign(input: 0, with: secretKey)
/// ```
public struct TransactionSigner {
    /// Creates a signer.
    ///
    /// - Parameters:
    ///   - tx: The transaction to sign.
    ///   - prevouts: The outputs the transaction spends, one per input, in order.
    ///   - sighashType: The signature hash type for the signatures; `nil` is only valid for taproot inputs, where
    ///     it means `SIGHASH_DEFAULT`.
    public init(tx: Transaction, prevouts: [TransactionOutput], sighashType: SighashType? = .all) {
        self.tx = tx
        self.prevouts = prevouts
        self.sighashType = sighashType
    }

    /// The transaction, with every signature made so far.
    public private(set) var tx: Transaction

    /// The outputs the transaction spends, one per input, in order.
    public private(set) var prevouts: [TransactionOutput]

    /// The signature hash type for the next signatures; `nil` means `SIGHASH_DEFAULT`, for taproot inputs only.
    public var sighashType: SighashType?

    /// The output that `input` spends.
    private func prevout(_ input: Int) throws(TransactionSignerError) -> TransactionOutput {
        guard tx.ins.indices.contains(input) else { throw .signatureHash(.inputOutOfRange) }
        guard prevouts.indices.contains(input) else { throw .signatureHash(.prevoutsMismatch) }
        return prevouts[input]
    }

    /// The signature hash type for an ECDSA signature.
    private func ecdsaSighashType() throws(TransactionSignerError) -> SighashType {
        guard let sighashType else { throw .missingSighashType }
        return sighashType
    }

    /// Signs an input spending a multisig output: bare, P2SH (with `redeemScript`), P2WSH or P2SH-P2WSH (with
    /// `witnessScript`).
    ///
    /// - Parameters:
    ///   - input: The index of the input to sign.
    ///   - redeemScript: The multisig script, for a P2SH output.
    ///   - witnessScript: The multisig script, for a P2WSH or P2SH-P2WSH output.
    ///   - secretKeys: The keys to sign with, one signature each, in the order of their public keys in the script.
    /// - Returns: The transaction with the signed input, which is also ``tx`` from now on.
    /// - Throws: ``TransactionSignerError/unsupportedScript`` unless the previous output is a multisig output of
    ///   the kind the scripts given say.
    @discardableResult
    public mutating func sign(
        input: Int, redeemScript: Script? = nil, witnessScript: Script? = nil, with secretKeys: [SecretKey]
    ) throws(TransactionSignerError) -> Transaction {
        let sighashType = try ecdsaSighashType()
        let prevout = try prevout(input)
        let lockScript = prevout.script

        guard
            // Bare multisig
            redeemScript == nil && witnessScript == nil && lockScript.isPayToMultisig

                // P2SH with multisig redeem script
                || (redeemScript != nil && witnessScript == nil && lockScript == .payToScriptHash(redeemScript!)
                    && redeemScript!.isPayToMultisig)

                // P2WSH with multisig witness script
                || (redeemScript == nil && witnessScript != nil && lockScript == .payToWitnessScriptHash(witnessScript!)
                    && witnessScript!.isPayToMultisig)

                // P2SH-P2WSH with multisig redeem script
                || ( /*redeemScript != nil && */
                witnessScript != nil && lockScript == .payToScriptHash(.payToWitnessScriptHash(witnessScript!))
                    && witnessScript!.isPayToMultisig)
        else { throw .unsupportedScript }

        let sighash: [UInt8]
        do throws(Transaction.SignatureHashError) {
            sighash =
                if let witnessScript {
                    try tx.segwitSignatureHash(
                        input: input, sighashType: sighashType, scriptCode: witnessScript, prevout: prevout)
                } else {
                    try tx.legacySignatureHash(
                        input: input, sighashType: sighashType, scriptCode: redeemScript ?? lockScript)
                }
        } catch {
            throw .signatureHash(error)
        }

        var sigs = [[UInt8]]()
        for secretKey in secretKeys {
            let sig = secretKey.ecdsaSignature(forHash: sighash)
            let sigExt = ECDSASignature.Extended(sig, sighashType: sighashType)
            sigs.append(sigExt.serialized)
        }
        if let redeemScript { sigs.append(redeemScript.data) }
        if let witnessScript { sigs.append(witnessScript.data) }

        if let witnessScript {
            let witness = [[]] + sigs
            tx.ins[input].witness = .init(witness)
            if lockScript.isPayToScriptHash {
                let redeemScriptP2WSH = Script.payToWitnessScriptHash(witnessScript)
                tx.ins[input].script = [.encodeMinimally(redeemScriptP2WSH.data)]
            }
        } else {
            let unlockScript = Script([.zero] + sigs.map { Script.Operation.encodeMinimally($0) })
            tx.ins[input].script = unlockScript
        }
        return tx
    }

    /// Signs an input spending a P2PK, P2PKH, P2WPKH, P2SH-P2WPKH or taproot (key path) output with one key.
    ///
    /// - Parameters:
    ///   - input: The index of the input to sign.
    ///   - secretKey: The key to sign with.
    /// - Returns: The transaction with the signed input, which is also ``tx`` from now on.
    /// - Throws: ``TransactionSignerError/unsupportedScript`` unless the previous output is one of those kinds,
    ///   for `secretKey` where it commits to a key hash.
    @discardableResult
    public mutating func sign(input: Int, with secretKey: SecretKey) throws(TransactionSignerError) -> Transaction {
        let prevout = try prevout(input)
        let lockScript = prevout.script

        let pubkeyHash = [UInt8](Hash160.hash(data: secretKey.publicKey.data))
        let redeemScript = Script.payToWitnessPubkeyHash(pubkeyHash)

        // The output must be one for this key: a signature by another key would be invalid.
        guard
            lockScript == .payToPubkey(secretKey.publicKey) || lockScript == .payToPubkeyHash(pubkeyHash)
                || lockScript == .payToWitnessPubkeyHash(pubkeyHash) || lockScript == .payToScriptHash(redeemScript)
                || lockScript == .payToTaproot(internalKey: secretKey.xOnlyPublicKey)
        else { throw .unsupportedScript }

        let sigData: [UInt8]
        if lockScript.isPayToTaproot {
            let sighash: [UInt8]
            do throws(Transaction.SignatureHashError) {
                sighash = try tx.taprootSignatureHash(input: input, sighashType: sighashType, prevouts: prevouts)
            } catch {
                throw .signatureHash(error)
            }
            let sig = secretKey.taprootSecretKey().schnorrSignature(forHash: sighash)
            sigData = SchnorrSignature.Extended(sig, sighashType: sighashType).serialized
        } else {
            let sighashType = try ecdsaSighashType()
            let sighash: [UInt8]
            do throws(Transaction.SignatureHashError) {
                if lockScript.isPayToWitnessKeyHash || lockScript.isPayToScriptHash {
                    // Segwit version 0, native or nested in P2SH (whose script code is implied only when native).
                    let scriptCode = lockScript.isPayToWitnessKeyHash ? nil : Script.segwitPKHScriptCode(pubkeyHash)
                    sighash = try tx.segwitSignatureHash(
                        input: input, sighashType: sighashType, scriptCode: scriptCode, prevout: prevout)
                } else {
                    sighash = try tx.legacySignatureHash(input: input, sighashType: sighashType, scriptCode: lockScript)
                }
            } catch {
                throw .signatureHash(error)
            }
            let sig = secretKey.ecdsaSignature(forHash: sighash)
            sigData = ECDSASignature.Extended(sig, sighashType: sighashType).serialized
        }

        // For pay-to-public key we just need to sign the hash and add the signature to the input's unlock script.
        var witnessData: [[UInt8]] = [sigData]
        if lockScript.isPayToPubkeyHash || lockScript.isPayToWitnessKeyHash || lockScript.isPayToScriptHash {
            // For pay-to-public-key-hash we need to also add the public key to the unlock script.
            witnessData.append(secretKey.publicKey.data)
        }
        if lockScript.isPayToWitnessKeyHash || lockScript.isPayToScriptHash || lockScript.isPayToTaproot {
            // For pay-to-witness-public-key-hash we sign a different hash and we add the signature and public key to the input's _witness_.
            tx.ins[input].witness = .init(witnessData)
        }
        if lockScript.isPayToPubkey || lockScript.isPayToPubkeyHash {
            let ops = witnessData.map { Script.Operation.pushBytes($0) }
            tx.ins[input].script = .init(ops)
        }
        if lockScript.isPayToScriptHash {
            tx.ins[input].script = [.encodeMinimally(redeemScript.data)]
        }
        return tx
    }
}
