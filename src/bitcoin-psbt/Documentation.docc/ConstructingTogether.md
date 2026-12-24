# Constructing a Transaction Together

Build a transaction that several parties add inputs and outputs to, with version 2 PSBTs.

## Overview

A version 0 PSBT holds its whole unsigned transaction, so its inputs and outputs are fixed once it's created. A version 2 PSBT, defined by [BIP370](https://github.com/bitcoin/bips/blob/master/bip-0370.mediawiki), holds each input's outpoint and sequence, and each output's amount and script, in their own maps instead. That lets a new role, the constructor, add and remove inputs and outputs after the PSBT is created, as when several parties fund a transaction together.

The PSBT's ``PartiallySignedTransaction/modifiable`` flags say what constructors may still change. The creator sets them, and they only ever get cleared: by constructors once they're done, and by signers, so that a transaction doesn't change after it's signed.

## Let constructors add inputs and outputs

Create a version 2 PSBT that lets constructors add both inputs and outputs:

```swift
var psbt = try PartiallySignedTransaction(modifiable: [.inputs, .outputs])
```

Each party, as a constructor, adds its inputs and outputs. An input's map has the outpoint it spends, and what signers need about the output there, as for any PSBT:

```swift
try psbt.appendInput(.init(outpoint: alicesFunding.outpoint(0), witnessPreviousOutput: alicesFunding.outs[0]))
try psbt.appendOutput(.init(value: 49_000, script: .payToWitnessPubkeyHash(SecretKey().publicKey)))
try psbt.appendInput(.init(outpoint: bobsFunding.outpoint(0), witnessPreviousOutput: bobsFunding.outs[0]))
try psbt.appendOutput(.init(value: 69_000, script: .payToWitnessPubkeyHash(SecretKey().publicKey)))
```

When everyone is done, clear the flags, so that nothing else can be added:

```swift
try psbt.disallowModifying([.inputs, .outputs])
```

Then each party signs its input, and the PSBT is finalized as any other:

```swift
try psbt.sign(input: 0, using: alice)
try psbt.sign(input: 1, using: bob)
psbt.finalize()
let transaction = try psbt.extractTransaction()
```

Signing clears the flags too: a `SIGHASH_ALL` signature commits to every input and output, so after one, neither can change.

## Sign an incomplete transaction

Some sighash types commit to only part of the transaction, which lets a party sign before the transaction is complete. With `SIGHASH_SINGLE|SIGHASH_ANYONECANPAY`, a signature commits to its own input and to the output at the same index, and nothing else. That makes an offer anyone can take: here Alice spends 50,000 satoshis provided she's paid 60,000.

```swift
var offer = try PartiallySignedTransaction(modifiable: [.inputs, .outputs])
try offer.appendInput(.init(outpoint: alicesFunding.outpoint(0), witnessPreviousOutput: alicesFunding.outs[0]))
try offer.appendOutput(.init(value: 60_000, script: .payToWitnessPubkeyHash(alice.publicKey)))
offer[input: 0].sighashType = .sighash(.singleAnyCanPay)
try offer.sign(input: 0, using: alice, allowing: [.singleAnyCanPay])
```

Alice's signature updates the flags as [BIP370](https://github.com/bitcoin/bips/blob/master/bip-0370.mediawiki) says. Inputs may still be added, since the signature is `SIGHASH_ANYONECANPAY`. Outputs may not, since it isn't `SIGHASH_NONE`. And ``PartiallySignedTransaction/Modifiable/hasSighashSingle`` records that the PSBT has a `SIGHASH_SINGLE` signature, so the constructor keeps its input and output at their index.

Bob takes the offer: he adds an input that pays the difference and the fee, and signs it.

```swift
try offer.appendInput(.init(outpoint: bobsFunding.outpoint(0), witnessPreviousOutput: bobsFunding.outs[0]))
try offer.sign(input: 1, using: bob)
```

Bob's `SIGHASH_ALL` signature clears the inputs flag, and the transaction is complete.

## Identify the PSBT as it changes

Updaters of a version 2 PSBT may also set its inputs' sequences, with ``PartiallySignedTransaction/setSequence(_:ofInput:)``; set them before inputs are signed, since signatures commit to them. Since a sequence changes the transaction's ID, a version 2 PSBT is identified by its ``PartiallySignedTransaction/uniqueID`` instead, which is the same whatever the sequences. Combiners use it to tell whether two PSBTs are of the same transaction.

```swift
let id = try psbt.uniqueID
try psbt.setSequence(.init(0xffff_fffd), ofInput: 0)
// psbt.uniqueID == id
```

Inputs can also require a lock time, with ``PartiallySignedTransaction/Input/requiredTimeLocktime`` or ``PartiallySignedTransaction/Input/requiredHeightLocktime``. The transaction's ``PartiallySignedTransaction/locktime`` is then the latest the inputs require, or ``PartiallySignedTransaction/fallbackLocktime`` when none does.

## Convert between versions

Software that reads only version 0 PSBTs can't read version 2 ones. Convert a PSBT for it with ``PartiallySignedTransaction/converted(to:)``, which keeps the transaction and every field:

```swift
let v0 = try psbt.converted(to: .v0)
```

A version 0 PSBT has no ``PartiallySignedTransaction/modifiable`` flags or required lock times, so a PSBT with required lock times can't be converted. A version 0 PSBT converts to a version 2 PSBT that constructors can't change.
