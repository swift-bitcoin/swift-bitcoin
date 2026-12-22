# Updating from Output Descriptors

Fill a PSBT's inputs and outputs in from the output descriptors of a wallet, for taproot and Miniscript outputs too.

## Overview

An output descriptor, as `wpkh(xpub/0/*)` or `tr(xpub/0/*)`, describes the outputs a wallet receives to: their scripts, and the keys that can spend them. A wallet that knows the descriptor of an output knows everything a signer needs to spend it. ``PartiallySignedTransaction/update(input:with:)`` adds it to an input's map, and ``PartiallySignedTransaction/update(output:with:)`` to an output's, so updaters don't need to set each field themselves.

Descriptors come from the BitcoinWallet module, and Miniscript from BitcoinMiniscript.

```swift
import BitcoinMiniscript
import BitcoinWallet
```

## Spend a taproot output

A descriptor with a range, as `/0/*`, stands for many outputs. Derive the one the input spends before updating from it, so that every key of the descriptor stands for one public key. Here the wallet's keys come from its BIP32 `seed`:

```swift
let master = try ExtendedKey(seed: seed)
let account = master.derive(child: 86, harden: true).serialized
let descriptor = try Descriptor(parsing: "tr(\(account)/0/*)").derived(at: 0)
let previousOutput = TransactionOutput(value: 100_000, script: descriptor.outputScript!)
```

Then add the output the input spends, as for any input, and update the input from the descriptor:

```swift
var psbt = try PartiallySignedTransaction(unsigned)
psbt[input: 0].witnessPrevout = previousOutput
try psbt.update(input: 0, with: descriptor)
```

For a `tr()` descriptor, that adds the internal key, the merkle root and the leaf scripts of its script tree, and the origin of each key, as [BIP371](https://github.com/bitcoin/bips/blob/master/bip-0371.mediawiki) defines. The signer signs by the key path when its key is the internal key, and by every leaf whose script has its key:

```swift
let secretKey = descriptor.keys[0].secretKey!
try psbt.sign(input: 0, using: secretKey)
psbt.finalize()
```

The finalizer spends by the key path when there's a key-path signature, and otherwise by the leaf with the smallest witness.

## Spend a Miniscript output

Miniscript describes spending conditions that combine keys, hashes and timelocks, as in this `wsh()` descriptor: Alice and Bob together, or Alice alone once the output is 144 blocks old. `alice` and `bob` are their extended keys:

```swift
let descriptor = try Descriptor(
    parsing: "wsh(and_v(v:pk(\(alice)/0/*),or_d(pk(\(bob)/0/*),older(144))))"
).derived(at: 4)
```

Updating from it adds the witness script and the origins of its keys. Signers sign the witness script as any other, and the finalizer satisfies it as Miniscript: from the input's signatures and hash preimages, and the timelocks the transaction's lock time and the input's sequence allow, it builds the smallest witness that a third party can't change. When it can't satisfy the script, ``PartiallySignedTransaction/finalize(allowMalleable:)`` says why:

```swift
try psbt.sign(input: 0, using: secretKeys[0])
psbt.finalize()  // [0: .satisfaction(.unavailable)]: Bob hasn't signed, and 144 blocks haven't passed.

try psbt.sign(input: 0, using: secretKeys[1])
psbt.finalize()  // [:]
```

## Describe change

A signer checks where the transaction's funds go before it signs. To show that an output is the wallet's own change, update it from the change descriptor, which adds the origins of its keys:

```swift
let change = try Descriptor(parsing: "wpkh(\(account)/1/*)").derived(at: 12)
try psbt.update(output: 0, with: change)
```

The signer can then derive the output's script from its own keys, and check that the output pays it back.
