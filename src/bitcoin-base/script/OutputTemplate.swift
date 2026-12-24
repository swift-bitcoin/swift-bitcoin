/// The standard form of an output script, with the keys, hashes or witness program it holds, as Bitcoin Core's
/// `Solver` recognizes it.
///
/// Get an output script's template with ``Script/outputTemplate``. Each case but ``nonStandard`` matches one of the
/// script builders, like ``Script/payToPubkeyHash(_:)-(PublicKey)``, and holds what that builder takes, hashed where the script
/// holds a hash. Keys are kept as the bytes the script holds: the script's form doesn't make them valid points.
public enum OutputTemplate: Hashable, Sendable {
    /// Pay to public key (P2PK): a compressed or uncompressed public key.
    case payToPubkey([UInt8])

    /// Pay to public key hash (P2PKH): the key's 20-byte HASH160.
    case payToPubkeyHash([UInt8])

    /// Pay to script hash (P2SH, BIP16): the redeem script's 20-byte HASH160.
    case payToScriptHash([UInt8])

    /// Bare multisig: `threshold` of the public keys, at most 20 of them, must sign.
    case payToMultisig(threshold: Int, keys: [[UInt8]])

    /// A provably unspendable output that carries data: `OP_RETURN` followed only by pushes.
    case nullData

    /// Pay to anchor (P2A, BIP433), the keyless segwit version 1 output.
    case payToAnchor

    /// Pay to witness public key hash (P2WPKH, BIP141): the key's 20-byte HASH160.
    case payToWitnessPubkeyHash([UInt8])

    /// Pay to witness script hash (P2WSH, BIP141): the witness script's 32-byte SHA256.
    case payToWitnessScriptHash([UInt8])

    /// Pay to taproot (P2TR, BIP341): the 32-byte x-only output key.
    case payToTaproot(outputKey: [UInt8])

    /// A witness program of a version, or a length, that has no meaning yet. Spending it is valid by consensus,
    /// pending a future soft fork, but not standard.
    case witnessUnknown(version: Int, program: [UInt8])

    /// None of the other forms.
    case nonStandard
}
