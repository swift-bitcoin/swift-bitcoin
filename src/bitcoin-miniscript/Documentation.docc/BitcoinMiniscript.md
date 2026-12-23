# ``BitcoinMiniscript``

@Metadata {
    @DisplayName("Bitcoin Miniscript")
    @TitleHeading("Swift Bitcoin Module")
}

_Miniscript_ is a language for writing (a subset of) Bitcoin Scripts in a structured way, enabling analysis, composition, generic signing and more. _BitcoinMiniscript_ implements the [Miniscript specification](https://bitcoin.sipa.be/miniscript/) ([BIP 379](https://github.com/bitcoin/bips/blob/master/bip-0379.md)): it parses Miniscript strings, type-checks and compiles them, and analyzes, satisfies, decodes and lifts them. It also compiles spending policies to Miniscript.

## Overview

> Modules: [Swift Bitcoin][swiftbitcoin] | [Crypto][crypto] | [Base][base] | Miniscript | [Miniscript Builder][miniscriptbuilder] | [Wallet][wallet] | [PSBT][psbt] | [Blockchain][blockchain] | [Transport][transport] | [RPC][rpc] | [Utility (bcutil)][bcutil] | [Node (bcnode)][bcnode]

The BOLT #3 received HTLC policy, parsed from its string form. ``Miniscript`` checks it against the full type system and compiles it to script operations:

```swift
import BitcoinBase
import BitcoinMiniscript

// Remote key: key1; Local key: key2; Revocation: key3
let miniscript = try Miniscript("andor(pk(\(key1Hex)),or_i(and_v(v:pkh(\(key2Hex)),hash160(\(paymentHashHex))),older(1008)),pk(\(key3Hex)))")

let asm = Script(miniscript.compiled).asm()
#expect(asm == "\(key1Hex) OP_CHECKSIG OP_NOTIF \(key3Hex) OP_CHECKSIG OP_ELSE OP_IF OP_DUP OP_HASH160 \(key2Hash) OP_EQUALVERIFY OP_CHECKSIGVERIFY OP_SIZE 32 OP_EQUALVERIFY OP_HASH160 \(paymentHashHex) OP_EQUAL OP_ELSE 1008 OP_CHECKSEQUENCEVERIFY OP_ENDIF OP_ENDIF")

#expect(miniscript.properties.type == .B)
#expect(miniscript.properties.mods.contains(.d))
#expect(miniscript.properties.k) // No timelock mixing
```

To write Miniscript as Swift expressions checked at compile time, or check Miniscript strings at compile time with the `#miniscript` macro, use [BitcoinMiniscriptBuilder][miniscriptbuilder].

## Type checking

Every Miniscript expression has a basic type (`B`, `K`, `V` or `W`) and a set of properties (`z`, `o`, `n`, `d`, `u`), and every fragment and wrapper places requirements on its arguments. For example `s:X` requires `X` to be `Bo`, and the first argument of `andor` must be `Bdu`.

``Miniscript`` applies all checks at runtime and throws a ``ParseError`` for invalid input, including a top-level expression that is not of type `B`. ``Miniscript/properties`` gives the complete type and properties, including the "k" property: no mixing of height- and time-based timelocks within one satisfaction.

## Script context

Miniscript is defined for two script contexts, P2WSH (`wsh()` descriptors) and Tapscript (`tr()` descriptors), which differ in a few rules:

| | P2WSH | Tapscript |
| --- | --- | --- |
| Keys | 33-byte compressed | 32-byte x-only |
| `multi` | ✓ | — |
| `multi_a` | — | ✓ |
| `d:X` has `u` | — | ✓ |

Pass the context to ``Miniscript/init(_:context:allowRawKeyHashes:)``; it defaults to P2WSH.

## Malleability and sanity

Valid Miniscript isn't necessarily safe to use as a spending policy. ``MiniscriptProperties`` also reports the malleability properties of the specification: `s` (every satisfaction needs a signature), `f` (every dissatisfaction does) and `e` (a unique unconditional dissatisfaction), and from them ``MiniscriptProperties/isNonMalleable``: whether a third party could change a satisfaction without the signers.

``Miniscript/sanityIssues`` applies the checks of Bitcoin Core's `IsSane`, and report each problem as a ``SanityIssue``:

- non-malleable, requires a signature, and no timelock mixing (`k`);
- no public key used twice;
- the resource limits of the script context: script size (3600 bytes in P2WSH), the 201-operation limit and 100 witness elements of P2WSH, and the stack limit of 1000 elements while the script runs.

```swift
let timelocked = try Miniscript("or_i(pk(\(key1Hex)),older(144))")
#expect(timelocked.sanityIssues == [.noSignatureRequired]) // anyone can spend after 144 blocks
#expect(try Miniscript("or_d(pk(\(key1Hex)),and_v(v:pk(\(key2Hex)),older(144)))").isSane)
```

Resource limits use worst-case costs that follow the compiled script, as Bitcoin Core does, including that nobody can produce a hash dissatisfaction (a value known not to be the preimage).

## Analysis

``Miniscript/resources`` gives the worst-case cost of spending: for the largest satisfaction and dissatisfaction, the number of witness elements, their size in bytes with signatures at their largest (as Bitcoin Core estimates fees), the stack size and the operation count. ``Miniscript/analysis`` adds the type and properties of every subexpression, and prints as a report:

```swift
print(try Miniscript("or_i(pk(\(key1Hex)),older(144))").analysis)
// Script: 42 bytes
// Satisfaction: 2 elements, 75 bytes; stack 2; 5 operations
// Dissatisfaction: 2 elements, 3 bytes; stack 2; 5 operations
// Not sane: noSignatureRequired
// [Bdemk] or_i
//   [Bondusemk] c:
//     [Kondusemk] pk_k(…)
//   [Bzfmk] older(144)
```

Properties print in the specification's notation, with `m` for non-malleable and `k` for no timelock mixing.

## Satisfaction

``Miniscript/satisfaction(using:allowMalleable:)`` builds the witness that spends an expression, following Bitcoin Core's algorithm: of the ways to satisfy each subexpression with what is available, it keeps the non-malleable ones, then the smallest. Provide signatures, preimages and the spending transaction's timelocks with ``Satisfier``, or conform your own type to ``MiniscriptSatisfier`` to sign on demand.

```swift
let miniscript = try Miniscript("or_d(pk(\(key1Hex)),and_v(v:pk(\(key2Hex)),older(144)))")
let satisfier = Satisfier(signatures: [key2: signature2], sequence: 144)
let satisfaction = try miniscript.satisfaction(using: satisfier)
// `satisfaction.witness`, bottom element first, followed by the witness script, spends the P2WSH output.
```

The result is a ``Satisfaction``; the call throws ``SatisfactionError/malleable`` when every available satisfaction is one a third party could change, unless you pass `allowMalleable`.

## Decoding scripts

``Miniscript/init(decoding:context:keys:allowRawKeyHashes:)`` recovers the expression from a script, for example a witness script found in a transaction. Only the canonical encoding of an expression decodes. A `pkh` script contains only the hash of its key, so pass the keys that might appear in `keys`:

```swift
let decoded = try Miniscript(decoding: Script(miniscript.compiled), keys: [key1, key2])
#expect(decoded.description == miniscript.description)
```

To decode a `pkh` whose key you don't know, pass `allowRawKeyHashes`: the key hash then appears as `expr_raw_pkh(H)`, rust-miniscript's extension for it. Such an expression is satisfiable by a ``MiniscriptSatisfier`` that finds the key for the hash with ``MiniscriptSatisfier/publicKey(forKeyHash:in:)``, as ``Satisfier`` does from its signatures. It isn't part of the specification, so ``Miniscript/init(_:context:allowRawKeyHashes:)`` parses it only with the same flag, and descriptors and the macro never accept it.

## Policies

A ``Policy`` states the spending conditions without choosing the script, in the [policy language][policy]: `pk`, `after`, `older`, the hash conditions, `and`, `or` and `thresh`, with `UNSATISFIABLE` and `TRIVIAL`. In `or`, a weight `N@` before a branch says how likely it is to be used. ``Policy/compile(context:)`` finds the cheapest non-malleable Miniscript expression for it, with rust-miniscript's compiler: of the fragments and wrappers that implement each part, it keeps those that minimize the script size plus the expected size of the witness.

```swift
let policy = try Policy("or(99@pk(\(key1Hex)),1@and(pk(\(key2Hex)),older(144)))")
let miniscript = try policy.compile()
#expect(miniscript.description == "or_d(pk(\(key1Hex)),and_v(v:pkh(\(key2Hex)),older(144)))")
```

The compiler throws a ``PolicyError`` for a policy that some satisfaction needs no signature for, that repeats a key, mixes heights and times, or doesn't fit the context's resource limits. Its cost grows quickly with the nesting of `or`s: compile policies of the size of real spending conditions.

## Lifting

``Miniscript/lifted()`` and ``Policy/lifted`` give the ``SemanticPolicy`` of an expression: what can spend it, as thresholds of keys, timelocks and hashes, whichever script implements it. Compare the ``SemanticPolicy/normalized`` forms to check that a script does what a policy says, and analyze it:

```swift
let lifted = try Miniscript("andor(pk(\(key1Hex)),older(144),pk(\(key2Hex)))").lifted()
#expect(lifted.description == "or(and(pk(\(key1Hex)),older(144)),pk(\(key2Hex)))")
#expect(lifted.minimumKeys == 1)
#expect(lifted.relativeTimelocks == [144])
#expect(lifted.at(sequence: .init(locktimeBlocks: 10)!).description == "pk(\(key2Hex))") // before 144 blocks, only key2
```

Lifting fails for expressions that mix timelocks or exceed the resource limits, whose conditions their scripts don't enforce.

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
[policy]: https://bitcoin.sipa.be/miniscript/
