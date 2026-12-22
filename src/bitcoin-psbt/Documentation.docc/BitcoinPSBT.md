# ``BitcoinPSBT``

@Metadata {
    @DisplayName("Bitcoin PSBT")
    @TitleHeading("Swift Bitcoin framework")
}

Bitcoin PSBT (Partially Signed Bitcoin Transaction) corresponds to the implementation of BIP174, BIP370 and others.

## Overview

> Swift Bitcoin modules: [Bitcoin (umbrella)][bitcoin] | [Crypto][crypto] | [Base][base] | [Miniscript][miniscript] | [Wallet][wallet] | PSBT | [Blockchain][blockchain] | [Transport][transport] | [RPC][rpc] | [Utility (bcutil)][bcutil] | [Node (bcnode)][bcnode]

_BitcoinPSBT_ example. Updaters set the fields of input and output maps through ``PartiallySignedTransaction/subscript(input:)`` and ``PartiallySignedTransaction/subscript(output:)``; the transaction's own fields, as outpoints and amounts, stay as the creator or constructors made them.

```swift
import BitcoinPSBT

// Creator
// `tx` is a multisig transaction with P2SH and P2SH-P2WSH inputs and 2 outputs.
var psbt = try PartiallySignedTransaction(tx)

// Updater 1
// …
psbt[input: 0].previousTransaction = fund1
psbt[input: 0].redeemScript = redeem0
psbt[input: 0].derivationPaths[pubkey0] = path0
psbt[input: 0].derivationPaths[pubkey1] = path1

psbt[input: 1].witnessPrevout = fund0.outs[1]
psbt[input: 1].redeemScript = redeem1
psbt[input: 1].witnessScript = witness
psbt[input: 1].derivationPaths[pubkey2] = path2
psbt[input: 1].derivationPaths[pubkey3] = path3

psbt[output: 0].derivationPaths[pubkey4] = path4
psbt[output: 1].derivationPaths[pubkey5] = path5

// Second updater
// …
psbt[input: 0].setSighashType(.all)
psbt[input: 1].setSighashType(.all)

// Signer
// …
try psbt.sign(input: 0, using: secretKey0)
try psbt.sign(input: 1, using: secretKey1)

// Second signer
// …
try psbt.sign(input: 0, using: secretKey0)
try psbt.sign(input: 1, using: secretKey1)

// Combiner
// …
try psbt.combine(with: psbt2)

// Finalizer
// …
psbt.finalize()

// Extractor
// …
let signed = try psbt.extractTransaction()
```

### Version 2

A v2 PSBT ([BIP370][bip370]) has no unsigned transaction: each input and output map has its own outpoint, sequence, amount and script, and constructors can add inputs and outputs after the creator. ``PartiallySignedTransaction/unsignedTransaction`` is the transaction those fields make, with the lock time BIP370 determines from the inputs' required lock times, and ``PartiallySignedTransaction/uniqueID`` identifies the PSBT as its sequences change. Signers update ``PartiallySignedTransaction/modifiable`` with what their signatures still let constructors change.

```swift
// Creator
var psbt = try PartiallySignedTransaction(fallbackLocktime: .disabled, modifiable: [.inputs, .outputs])

// Constructors
try psbt.appendInput(.init(outpoint: funding.outpoint(0), witnessPrevout: funding.outs[0]))
try psbt.appendOutput(.init(value: 90_000, script: .payToWitnessPubkeyHash(pubkey)))
try psbt.disallowModifying([.inputs, .outputs])

// Signer: a SIGHASH_ALL signature stops inputs and outputs from being added or removed.
try psbt.sign(input: 0, using: secretKey)

// Finalizer and extractor
psbt.finalize()
let tx = try psbt.extractTransaction()
```

Signers sign with `SIGHASH_ALL` only, unless told what else they may sign with: `sign(input: 0, using: secretKey, allowing: [.all, .singleAnyCanPay])`.

``PartiallySignedTransaction/convert(to:)`` converts between v0 and v2 PSBTs of the same transaction, and v2 updaters set sequences with ``PartiallySignedTransaction/setSequence(_:ofInput:)``.

### With descriptors and Miniscript

An updater can fill an input in from the `Descriptor` of the output it spends: ``PartiallySignedTransaction/update(input:with:)`` adds the witness script of a `wsh()` and the BIP32 origins of its keys, or for a `tr()` the internal key, merkle root, leaf scripts and key origins of [BIP371][bip371]. ``PartiallySignedTransaction/update(output:with:)`` does the same for an output, such as change.

The signer signs any witness script that has its key, and taproot inputs by their key path and in every leaf with their key. The finalizer satisfies witness scripts and taproot leaves as Miniscript, as rust-miniscript's does: it decodes the script and builds its smallest non-malleable witness from the input's signatures and preimages and the transaction's timelocks, and for taproot uses the key path when it can, otherwise the cheapest leaf. ``PartiallySignedTransaction/finalize(allowMalleable:)`` returns the inputs it couldn't finalize, with why.

```swift
let descriptor = try Descriptor(parsing: "wsh(and_v(v:pk(\(xprv1)/0/*),or_d(pk(\(xpub2)/0/*),older(144))))").derived(at: 4)
var psbt = try PartiallySignedTransaction(tx)
psbt[input: 0].witnessPrevout = prevout
try psbt.update(input: 0, with: descriptor)
try psbt.sign(input: 0, using: descriptor.keys[0].secretKey!)
let incomplete = psbt.finalize() // [0: .satisfaction(.unavailable)] before 144 blocks, without the second key
```

<!-- links -->

[bip370]: https://github.com/bitcoin/bips/blob/master/bip-0370.mediawiki
[bip371]: https://github.com/bitcoin/bips/blob/master/bip-0371.mediawiki

[bitcoin]: /documentation/bitcoin
[crypto]: /documentation/bitcoincrypto
[base]: /documentation/bitcoinbase
[miniscript]: /documentation/bitcoinminiscript
[wallet]: /documentation/bitcoinwallet
[psbt]: /documentation/bitcoinpsbt
[blockchain]: /documentation/bitcoinblockchain
[transport]: /documentation/bitcointransport
[rpc]: /documentation/bitcoinrpc
[bcnode]: /documentation/bitcoinnode
[bcutil]: /documentation/bitcoinutility
