# Getting Started with PSBTs

Pay from a watch-only wallet, with a transaction that a separate signer signs.

## Overview

A wallet that holds no keys can still prepare payments: it knows its addresses and the coins they received. It creates a PSBT for the payment and sends it to the signer that holds the keys, as a hardware wallet does. The signer checks what it's asked to sign, signs it, and sends it back; the wallet then finalizes the transaction and broadcasts it.

Each step is one of the roles that [BIP174](https://github.com/bitcoin/bips/blob/master/bip-0174.mediawiki) defines:

| Role | What it does | API |
| --- | --- | --- |
| Creator | Makes the PSBT from an unsigned transaction. | ``PartiallySignedTransaction/init(_:)-(Transaction)`` |
| Updater | Adds what signers need, as the output each input spends. | ``PartiallySignedTransaction/subscript(input:)`` |
| Signer | Signs the inputs it has keys for. | ``PartiallySignedTransaction/sign(input:using:allowing:)`` |
| Combiner | Merges the PSBTs of several signers. | ``PartiallySignedTransaction/combine(with:onConflict:)`` |
| Input finalizer | Builds each input's final script signature and witness. | ``PartiallySignedTransaction/finalize(allowMalleable:)`` |
| Transaction extractor | Takes out the signed transaction. | ``PartiallySignedTransaction/extractTransaction()`` |

One program can play every role, or each can be a different device. This article plays them in turn, for a payment from a pay-to-witness-public-key-hash address.

### Add the package

Add Swift Bitcoin to your package's dependencies, and the `BitcoinPSBT` product to your target's. The examples also use `BitcoinBase` for transactions, `BitcoinCrypto` for keys and `BitcoinWallet` for addresses, or you can import the umbrella `Bitcoin` library instead.

```swift
import BitcoinBase
import BitcoinCrypto
import BitcoinPSBT
import BitcoinWallet
```

## Create the PSBT

The signer holds the secret key. The wallet knows the key's address, and the transaction that paid 100,000 satoshis to it:

```swift
let secretKey = SecretKey()
let address = SegwitAddress(secretKey.pubkey)
let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [address.out(100_000)])
```

To pay 60,000 satoshis, the wallet makes a transaction that spends the funding output, pays the recipient, and returns 39,000 satoshis to a change address, leaving 1,000 satoshis as the fee. As the creator, it makes a PSBT of the transaction:

```swift
let recipient = SegwitAddress(SecretKey().pubkey)
let change = SegwitAddress(SecretKey().pubkey)

let unsigned = Transaction(
    version: .v2,
    ins: [.init(outpoint: funding.outpoint(0))],
    outs: [recipient.out(60_000), change.out(39_000)])
var psbt = try PartiallySignedTransaction(unsigned)
```

The PSBT has an empty map of fields for each input and output of the transaction.

## Update the inputs

A signer can't sign an input without knowing the output it spends: the signature of a segwit input commits to the amount it spends, and the output's script says what kind of signature to make. As the updater, the wallet adds the output to the input's map:

```swift
psbt[input: 0].witnessPrevout = funding.outs[0]
```

Inputs that spend legacy outputs need the whole previous transaction instead, in ``PartiallySignedTransaction/Input/previousTransaction``. Inputs that spend script hashes need their scripts, as ``PartiallySignedTransaction/Input/witnessScript``, and signers that derive their keys need the keys' origins in ``PartiallySignedTransaction/Input/derivationPaths``. To fill these in from an output descriptor, see <doc:Descriptors>.

Then the wallet sends the PSBT to the signer. A PSBT's text form is base64:

```swift
let request = psbt.base64
```

## Check and sign

The signer reads the PSBT, and checks what it pays before it signs. Here, the fee is what the inputs spend minus what the outputs pay:

```swift
var received = try PartiallySignedTransaction(base64: request)
let spent = received.ins.compactMap(\.witnessPrevout).reduce(0) { $0 + $1.value }
let sent = received.outs.reduce(0) { $0 + $1.value }
let fee = spent - sent  // 1,000 satoshis
```

Then it signs the input and sends the PSBT back:

```swift
try received.sign(input: 0, using: secretKey)
let response = received.base64
```

The signer signs wherever the key can spend the input, and adds nothing when it can't. By default, it signs only with `SIGHASH_ALL`, which commits to the whole transaction. A PSBT can ask for another sighash type with ``PartiallySignedTransaction/Input/sighashType``. Since that lets others change parts of the transaction after it's signed, the signer must allow it, as here for an input that asks for `SIGHASH_SINGLE|SIGHASH_ANYONECANPAY`:

```swift
try psbt.sign(input: 1, using: secretKey, allowing: [.all, .singleAnyCanPay])
```

## Finalize and extract

Back at the wallet, the input finalizer turns the signature into the input's witness, and the transaction extractor takes out the signed transaction, ready to broadcast:

```swift
var signed = try PartiallySignedTransaction(base64: response)
let failures = signed.finalize()
let transaction = try signed.extractTransaction()
```

``PartiallySignedTransaction/finalize(allowMalleable:)`` returns the inputs it couldn't finalize, with why, as a missing signature. It's empty here, since every input is signed.

## Handle errors

Every method throws ``PartiallySignedTransactionError``, so you can match its cases directly. Errors about a field name it, with the map it's in and its key type. An error's description says what's wrong in a phrase, and a field's is its name in the BIP, as `PSBT_IN_REDEEM_SCRIPT`:

```swift
do {
    let psbt = try PartiallySignedTransaction(base64: text)
    print("\(psbt.ins.count) inputs")
} catch .invalidBase64 {
    print("That isn't base64.")
} catch .invalidValue(let field) {
    print("The field \(field) isn't valid.")
} catch {
    print("That isn't a PSBT: \(error).")
}
```

For the magic bytes alone, `cHNidP8=`, that prints "That isn't a PSBT: the global map is missing or malformed."

## Next steps

- <doc:MultipleSigners> collects the signatures of several signers, as a multisig wallet does.
- <doc:ConstructingTogether> builds a transaction that several parties add inputs and outputs to.
- <doc:Descriptors> fills inputs and outputs in from output descriptors, for taproot and Miniscript too.
