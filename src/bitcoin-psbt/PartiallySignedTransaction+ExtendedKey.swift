public import struct BitcoinBase.SighashType
import struct BitcoinCrypto.PublicKey
import struct BitcoinCrypto.SecretKey
public import struct BitcoinWallet.ExtendedKey

// Signing with an extended key (BIP32), by the derivation paths of the inputs.
extension PartiallySignedTransaction {
    /// Signs every input that has a key derived from an extended key, as BIP174's signer does with a BIP32 wallet,
    /// and returns the indices of the inputs it signed.
    ///
    /// The signer finds its keys by the inputs' ``Input/derivationPaths`` and ``Input/tapDerivationPaths``,
    /// which the updater filled in. A path that starts at the extended key's fingerprint leads to a key of the
    /// wallet: the signer derives the key along the path, checks that it's the input's key, and signs the input
    /// with it as ``sign(input:using:allowing:)`` does. Pass the master key, or the extended key that the paths
    /// start at, as an account key when the descriptor has no key origins.
    ///
    /// ```swift
    /// let master = try ExtendedKey(seed: seed)
    /// let signed = try psbt.sign(using: master)
    /// print(signed)  // [0, 2]
    /// ```
    ///
    /// Signing is all or nothing: when an input can't be signed, the signer throws and the PSBT is unchanged.
    ///
    /// - Parameters:
    ///   - key: The private extended key to derive the keys from.
    ///   - allowedSighashTypes: The sighash types the signer may sign with; `SIGHASH_DEFAULT` counts as
    ///     `SIGHASH_ALL`.
    /// - Returns: The indices of the inputs that have new signatures, in order.
    /// - Throws: An error of ``sign(input:using:allowing:)`` for an input that has one of the wallet's keys.
    /// - Precondition: `key` has its secret key.
    @discardableResult
    public mutating func sign(using key: ExtendedKey, allowing allowedSighashTypes: [SighashType] = [.all])
        throws(PartiallySignedTransactionError) -> [Int]
    {
        precondition(key.isPrivate, "Signing takes a private extended key.")
        var signed = self
        var indices = [Int]()
        for i in ins.indices {
            let unsigned = signed.ins[i]
            for secretKey in Self.secretKeys(of: ins[i], derivedFrom: key) {
                try signed.sign(input: i, using: secretKey, allowing: allowedSighashTypes)
            }
            if signed.ins[i] != unsigned { indices.append(i) }
        }
        self = signed
        return indices
    }

    /// The secret keys of `input` that derive from `key`: those whose derivation paths start at its fingerprint.
    private static func secretKeys(of input: Input, derivedFrom key: ExtendedKey) -> [SecretKey] {
        let fingerprint = key.fingerprint
        var keys = [SecretKey]()
        func add(_ secretKey: SecretKey?, if matches: (SecretKey) -> Bool) {
            guard let secretKey, matches(secretKey), !keys.contains(secretKey) else { return }
            keys.append(secretKey)
        }
        for (publicKey, path) in input.derivationPaths where path.fingerprint == fingerprint {
            add((try? key.derived(path))?.secretKey) { PublicKey($0) == publicKey }
        }
        // Taproot keys are x-only.
        for (publicKey, source) in input.tapDerivationPaths where source.path.fingerprint == fingerprint {
            add((try? key.derived(source.path))?.secretKey) { $0.xOnlyPublicKey == publicKey }
        }
        return keys
    }
}
