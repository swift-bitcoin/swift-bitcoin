# ``BitcoinPSBT``

@Metadata {
    @DisplayName("Bitcoin PSBT")
    @TitleHeading("Swift Bitcoin Module")
}

Create, update, sign, combine and finalize partially signed Bitcoin transactions (PSBTs).

## Overview

> Modules: [Swift Bitcoin][swiftbitcoin] | [Crypto][crypto] | [Base][base] | [Miniscript][miniscript] | [Miniscript Builder][miniscriptbuilder] | [Wallet][wallet] | PSBT | [Blockchain][blockchain] | [Transport][transport] | [RPC][rpc] | [Utility (bcutil)][bcutil] | [Node (bcnode)][bcnode]

A partially signed Bitcoin transaction is a transaction together with everything its signers need to sign it: the outputs it spends, their scripts, and the keys that can sign them. Wallets pass PSBTs to one another, and to hardware signers, so that each adds what it knows until the transaction is complete. That makes PSBTs the common format for watch-only wallets, multisig wallets and transactions that several parties fund together.

BitcoinPSBT implements PSBTs as these Bitcoin Improvement Proposals define them:

- [BIP174][bip174], the PSBT format and the roles that process it.
- [BIP370][bip370], version 2 PSBTs, whose inputs and outputs can be added after they're created.
- [BIP371][bip371], the fields of taproot inputs and outputs.

A ``PartiallySignedTransaction`` goes through each role in turn:

```swift
var psbt = try PartiallySignedTransaction(unsigned)    // Creator
psbt[input: 0].witnessPreviousOutput = funding.outs[0] // Updater
try psbt.sign(input: 0, using: secretKey)              // Signer
psbt.finalize()                                        // Input finalizer
let transaction = try psbt.extractTransaction()        // Transaction extractor
```

Signers sign legacy, segwit and taproot inputs, and the finalizer completes standard scripts, multisig scripts and Miniscript. So a PSBT that spends outputs of [output descriptors][wallet] goes from creator to extractor without other code.

Start with <doc:GettingStarted>.

## Topics

### Essentials

- <doc:GettingStarted>
- ``PartiallySignedTransaction``

### Guides

- <doc:MultipleSigners>
- <doc:ConstructingTogether>
- <doc:Descriptors>

### Maps and fields

- ``PartiallySignedTransaction/Input``
- ``PartiallySignedTransaction/Output``
- ``PartiallySignedTransaction/Field``
- ``PartiallySignedTransaction/KeyType``
- ``PartiallySignedTransaction/UnknownKey``
- ``PartiallySignedTransaction/ProprietaryKey``

### Errors

- ``PartiallySignedTransactionError``
- ``FinalizationError``

<!-- links -->

[bip174]: https://github.com/bitcoin/bips/blob/master/bip-0174.mediawiki
[bip370]: https://github.com/bitcoin/bips/blob/master/bip-0370.mediawiki
[bip371]: https://github.com/bitcoin/bips/blob/master/bip-0371.mediawiki

[swiftbitcoin]: /documentation/swiftbitcoin
[crypto]: /documentation/bitcoincrypto
[base]: /documentation/bitcoinbase
[miniscript]: /documentation/bitcoinminiscript
[miniscriptbuilder]: /documentation/bitcoinminiscriptbuilder
[wallet]: /documentation/bitcoinwallet
[psbt]: /documentation/bitcoinpsbt
[blockchain]: /documentation/bitcoinblockchain
[transport]: /documentation/bitcointransport
[rpc]: /documentation/bitcoinrpc
[bcnode]: /documentation/bitcoinnode
[bcutil]: /documentation/bitcoinutility
