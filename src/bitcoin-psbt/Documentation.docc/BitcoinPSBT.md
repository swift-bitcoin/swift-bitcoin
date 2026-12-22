# ``BitcoinPSBT``

@Metadata {
    @DisplayName("Bitcoin PSBT")
    @TitleHeading("Swift Bitcoin framework")
}

Bitcoin PSBT (Partially Signed Bitcoin Transaction) corresponds to the implementation of BIP174, BIP370 and others.

## Overview

> Swift Bitcoin modules: [Bitcoin (umbrella)][bitcoin] | [Crypto][crypto] | [Base][base] | [Miniscript][miniscript] | [Wallet][wallet] | PSBT | [Blockchain][blockchain] | [Transport][transport] | [RPC][rpc] | [Utility (bcutil)][bcutil] | [Node (bcnode)][bcnode]

_BitcoinPSBT_ example:

```swift
import BitcoinPSBT

// Creator
// `tx` is a multisig transaction with with P2SH and P2SH-P2WSH inputs and 2 outputs.
let psbt = try PartiallySignedTx(tx)

// Updater 1
// …
psbt.update(input: 0, fund1)
psbt.update(input: 0, redeemScript: redeem0)
psbt.update(input: 0, pubkey0, path0)
psbt.update(input: 0, pubkey1, path1)

psbt.update(input: 1, fund0.outs[1])
psbt.update(input: 1, redeemScript: redeem1)
psbt.update(input: 1, witnessScript: witness)
psbt.update(input: 1, pubkey2, path2)
psbt.update(input: 1, pubkey3, path3)

psbt.update(out: 0, pubkey4, path4)
psbt.update(out: 1, pubkey5, path5)

// Second updater
// …
psbt.update(input: 0, SighashType.all)
psbt.update(input: 1, SighashType.all)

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
let tx = try psbt.extractTx()
```

### With descriptors and Miniscript

An updater can fill an input in from the `Descriptor` of the output it spends: ``PartiallySignedTx/update(input:with:)`` adds the witness script of a `wsh()` and the BIP32 origins of its keys, or for a `tr()` the internal key, merkle root, leaf scripts and key origins of [BIP371][bip371]. ``PartiallySignedTx/update(output:with:)`` does the same for an output, such as change.

The signer signs any witness script that has its key, and taproot inputs by their key path and in every leaf with their key. The finalizer satisfies witness scripts and taproot leaves as Miniscript, as rust-miniscript's does: it decodes the script and builds its smallest non-malleable witness from the input's signatures and preimages and the transaction's timelocks, and for taproot uses the key path when it can, otherwise the cheapest leaf. ``PartiallySignedTx/finalize(allowMalleable:)`` returns the inputs it couldn't finalize, with why.

```swift
let descriptor = try Descriptor(parsing: "wsh(and_v(v:pk(\(xprv1)/0/*),or_d(pk(\(xpub2)/0/*),older(144))))").derived(at: 4)
var psbt = try PartiallySignedTx(tx)
psbt.update(input: 0, prevout)
try psbt.update(input: 0, with: descriptor)
try psbt.sign(input: 0, using: descriptor.keys[0].secretKey!)
let incomplete = psbt.finalize() // [0: .satisfaction(.unavailable)] before 144 blocks, without the second key
```

<!-- links -->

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
