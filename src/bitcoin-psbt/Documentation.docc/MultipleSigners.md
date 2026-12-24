# Signing with Multiple Signers

Collect the signatures of several signers in one transaction, as a multisig wallet does.

## Overview

An output that takes several keys to spend, as a 2-of-2 multisig, needs a signature from each. Each signer gets its own copy of the PSBT and signs it; a combiner then merges the copies, and the finalizer builds the witness from all their signatures. The signers don't need to see each other's copies, and they can sign in any order.

## Describe the input

A coordinator, as the wallet that prepares the payment, creates the PSBT and updates it with everything the signers need. For a pay-to-witness-script-hash output, that's the output and the witness script whose hash it commits to:

```swift
let alice = SecretKey()
let bob = SecretKey()
let witnessScript = Script.payToMultisig(2, of: alice.publicKey, bob.publicKey)
let funding = Transaction(
    ins: [.init(outpoint: .coinbase)],
    outs: [.init(value: 100_000, script: .payToWitnessScriptHash(witnessScript))])
let unsigned = Transaction(
    version: .v2,
    ins: [.init(outpoint: funding.outpoint(0))],
    outs: [.init(value: 99_000, script: .payToWitnessPubkeyHash(SecretKey().publicKey))])

var psbt = try PartiallySignedTransaction(unsigned)
psbt[input: 0].witnessPreviousOutput = funding.outs[0]
psbt[input: 0].witnessScript = witnessScript
```

Signers that derive their keys from a master key, as hardware wallets do, find the keys to sign with by their origins: the fingerprint of the master key, and the derivation path from it. Add the origin of each key:

```swift
let aliceMaster = Fingerprint("d34db33f")!  // The fingerprints of their master keys.
let bobMaster = Fingerprint("b0b0b0b0")!
psbt[input: 0].derivationPaths[alice.publicKey] = DerivationPath(fingerprint: aliceMaster, indices: [0, 7])
psbt[input: 0].derivationPaths[bob.publicKey] = DerivationPath(fingerprint: bobMaster, indices: [0, 3])
```

Such a signer signs with its master key, with ``PartiallySignedTransaction/sign(using:allowing:)``: it derives the key of each origin that starts at the master key's fingerprint, and signs every input it can.

Before it signs, the signer checks that the witness script is the one the output commits to, and throws an error if it isn't; see ``PartiallySignedTransaction/checkForSigning(input:)``.

## Sign separately

Each signer signs its copy, which the coordinator sends to it as ``PartiallySignedTransaction/base64`` or ``PartiallySignedTransaction/serialized``:

```swift
var signedByAlice = psbt
try signedByAlice.sign(input: 0, using: alice)
var signedByBob = psbt
try signedByBob.sign(input: 0, using: bob)
```

Each copy now has one signature in ``PartiallySignedTransaction/Input/partialSignatures``.

## Combine and finalize

The combiner merges the copies into one PSBT with both signatures, which the finalizer can complete:

```swift
var combined = try signedByAlice.combined(with: signedByBob)
combined.finalize()
let transaction = try combined.extractTransaction()
```

PSBTs combine only when they're of the same transaction: ``PartiallySignedTransaction/combine(with:onConflict:)`` throws ``PartiallySignedTransactionError/combiningDifferentTransactions`` otherwise. Sign the same PSBT, rather than PSBTs that each signer creates, so that the transactions match.

## Resolve conflicts

When both PSBTs have a field with different values, the combiner keeps the value of the PSBT it combines into, as BIP174 allows. That happens when a signer signs twice with different sighash types, or when updaters disagree. To find out instead, reject conflicts:

```swift
do {
    try signedByAlice.combine(with: resigned, onConflict: .reject)
} catch .combiningConflictingValues(.input(.partialSignature)) {
    print("Two different signatures for one key.")
} catch .combiningConflictingValues {
    print("Both PSBTs have a field with different values.")
} catch {
    print("The PSBTs don't combine: \(error).")
}
```

Here `resigned` has a signature of Alice's with another sighash type, so the conflicting field is an input's ``PartiallySignedTransaction/Input/KeyType/partialSignature``. A rejected combination changes nothing.

## Agree on a sighash type

A PSBT can ask every signer of an input to sign with the same sighash type, with ``PartiallySignedTransaction/Input/sighashType``. Each signer must allow it, since other sighash types than `SIGHASH_ALL` let parts of the transaction change after it's signed:

```swift
resigned[input: 0].sighashType = .sighash(.allAnyCanPay)
try resigned.sign(input: 0, using: alice, allowing: [.all, .allAnyCanPay])
```

The finalizer doesn't finalize an input while a signature of it has another sighash type than the one the input asks for.
