# ``BitcoinWallet``

@Metadata {
    @DisplayName("Bitcoin Wallet")
    @TitleHeading("Swift Bitcoin Module")
}

Generate and decode Bitcoin addresses. Manage mnemonic seeds and derive Hierarchically Deterministic (HD) keys.

## Overview

> Modules: [Swift Bitcoin][swiftbitcoin] | [Crypto][crypto] | [Base][base] | [Miniscript][miniscript] | [Miniscript Builder][miniscriptbuilder] | Wallet | [PSBT][psbt] | [Blockchain][blockchain] | [Transport][transport] | [RPC][rpc] | [Utility (bcutil)][bcutil] | [Node (bcnode)][bcnode]

Use BitcoinWallet to generate addresses from public keys or scripts and to decode either legacy, segregated witness or taproot addresses.

Create private (_xprv_) and public (_xpub_) master keys from BIP32 seeds and use them to derive output keys. Generate and check BIP39 mnemonic phrases in ten languages:

```swift
let phrase = MnemonicPhrase(wordCount: 24)
let master = try ExtendedKey(seed: phrase.seed())
let account = try master.derived(at: 84, hardened: true).derived(at: 0, hardened: true)
    .derived(at: 0, hardened: true)
let origin = DerivationPath(fingerprint: master.fingerprint, steps: [.hardened(84), .hardened(0), .hardened(0)])
let descriptor = try Descriptor(parsing: "wpkh([\(origin)]\(account.neutered.serialized)/0/*)")
```

Sample code: _Bob sends 50 satoshis to Alice_.

```swift
// Bob gets paid.
let bobsSecretKey = SecretKey()
let bobsAddress = LegacyAddress(bobsSecretKey)

// The funding transaction, sending money to Bob.
let fundingTx = Transaction(ins: [.init(outpoint: .coinbase)], outs: [
    bobsAddress.out(100) // 100 satoshis
])

// Alice generates an address to give Bob.

let alicesSecretKey = SecretKey()
let alicesAddress = LegacyAddress(alicesSecretKey)

// Bob constructs, sings and broadcasts a transaction which pays Alice at her address.

// The spending transaction by which Bob sends money to Alice
let spendingTx = Transaction(ins: [
    .init(outpoint: fundingTx.outpoint(0)),
], outs: [
    alicesAddress.out(50) // 50 satoshis
])

// Sign the spending transaction.
let prevouts = [fundingTx.outs[0]]
var signer = TransactionSigner(tx: spendingTx, prevouts: prevouts)
let signedTx = try signer.sign(input: 0, with: bobsSecretKey)

// Verify transaction signatures.
try signedTx.verifyScripts(prevouts: prevouts)
```

## Miniscript descriptors

``Descriptor`` parses output descriptors, including Miniscript ones: `wsh(MINISCRIPT)` and `tr(KEY,TREE)`, where each leaf of the tree is a Tapscript Miniscript expression and `{A,B}` is a branch. A descriptor gives its output script and address, the largest witness spending it can need, and the witness itself:

```swift
let descriptor = try Descriptor(parsing: "wsh(or_d(pk(\(key1Hex)),and_v(v:pk(\(key2Hex)),older(144))))")
let output = TransactionOutput(value: 100_000, script: descriptor.outputScript!)
let fee = descriptor.maxWitnessSize! // weight units for the witness, at most
tx.ins[0].witness = .init(try descriptor.witness(using: Satisfier(signatures: [key1: signature1])))
```

Tapscript signatures commit to the leaf they are made for, so `tr()` descriptors take a satisfier per leaf: ``Descriptor/witness(allowMalleable:using:)`` gives each ``Descriptor/TapLeaf``, with its leaf hash and control block, and spends through the leaf with the smallest witness. 

## Key expressions and ranged descriptors

Keys in descriptors are key expressions ([BIP380][bip380]), ``DescriptorKey``: hex or WIF keys, or extended keys followed by derivation steps, optionally with the origin they were derived from. An extended key may end with a wildcard, `/*`, for every child: such a descriptor is *ranged*, and ``Descriptor/derived(at:)`` gives the one at an index. A `/<0;1>` step ([BIP389][bip389]) packs the receiving and change descriptors into one, which ``Descriptor/singlePathDescriptors`` gives:

```swift
let wallet = try Descriptor(parsing: "wpkh([d34db33f/84h/0h/0h]\(accountXpub)/<0;1>/*)")
let (receive, change) = (wallet.singlePathDescriptors[0], wallet.singlePathDescriptors[1])
let address = receive.derived(at: 0).address()
```

Miniscript under `wsh()` and in `tr()` leaves takes key expressions too (``DescriptorMiniscript``): `wsh(and_v(v:pk([d34db33f/48h/0h/0h/2h]xpub…/<0;1>/*),older(144)))`. It is type-checked when parsed, and compiles to a `Miniscript` with hex keys once every key stands for a single public key. Scripts, addresses and witnesses need that: they are `nil`, or throw, for a ranged descriptor until it is derived. ``DescriptorKey/keySource`` gives the BIP32 origin of a derived key, as PSBTs record it.

## Topics

### Addresses

- ``Address``
- ``LegacyAddress``
- ``SegwitAddress``
- ``TaprootAddress``
- ``AddressProtocol``
- ``WalletNetwork``

### Signing

- ``TransactionSigner``
- ``TransactionSignerError``

### Descriptors

- ``Descriptor``
- ``DescriptorKey``
- ``DescriptorMiniscript``
- ``DescriptorError``

### Hierarchically Deterministic (HD) extended keys

- ``ExtendedKey``
- ``DerivationPath``
- ``Fingerprint``
- ``ExtendedKeyError``

### Mnemonic

- ``MnemonicPhrase``
- ``MnemonicError``

<!-- links -->

[bip380]: https://github.com/bitcoin/bips/blob/master/bip-0380.mediawiki
[bip389]: https://github.com/bitcoin/bips/blob/master/bip-0389.mediawiki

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
