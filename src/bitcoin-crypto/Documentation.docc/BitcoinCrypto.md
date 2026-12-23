# ``BitcoinCrypto``

@Metadata {
    @DisplayName("Bitcoin Crypto")
    @TitleHeading("Swift Bitcoin Module")
}

Keys, signatures, hash functions and encodings for Bitcoin.

## Overview

> Modules: [Swift Bitcoin][swiftbitcoin] | Crypto | [Base][base] | [Miniscript][miniscript] | [Miniscript Builder][miniscriptbuilder] | [Wallet][wallet] | [PSBT][psbt] | [Blockchain][blockchain] | [Transport][transport] | [RPC][rpc] | [Utility (bcutil)][bcutil] | [Node (bcnode)][bcnode]

BitcoinCrypto has the cryptography Bitcoin is built on, and works on its own: with it alone you can make keys, sign and verify, hash, and encode addresses' payloads.

- Make secp256k1 key pairs, and sign and verify ECDSA, BIP340 Schnorr and recoverable signatures, with an API in the style of CryptoKit.
- Tweak keys, as BIP32 derivation and BIP341 taproot outputs do.
- Hash with the functions Bitcoin uses (``SHA256d``, ``Hash160``, ``RIPEMD160``, ``SipHash`` and BIP340 tagged hashes), each a swift-crypto `HashFunction`.
- Encode and decode Base58Check and Bech32 strings.

```swift
let secretKey = SecretKey()
let message = "Hello, Bitcoin!".utf8

let signature = secretKey.schnorrSignature(for: message)
secretKey.publicKey.isValidSignature(signature, for: message)  // true
```

### Use it with swift-crypto

BitcoinCrypto complements swift-crypto, or CryptoKit on Apple platforms, rather than replacing it: it adds the
cryptography Bitcoin needs that they lack, and builds on their types. Its hash functions are `HashFunction`s and
hash with only `import BitcoinCrypto`. Its ``SHA256`` is swift-crypto's own, though, as are `HMAC` and the other
hash functions, so import Crypto or CryptoKit alongside BitcoinCrypto to use them.

## Topics

### Keys

- ``SecretKey``
- ``PublicKey``

### Signatures

- ``ECDSASignature``
- ``SchnorrSignature``
- ``RecoverableSignature``

### Hash functions

- ``SHA256d``
- ``Hash160``
- ``RIPEMD160``
- ``SipHash``
- ``SHA256``
- ``CryptoKit/SHA256/Tag``

### Encodings

- ``Base58``
- ``Bech32``

<!-- links -->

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
