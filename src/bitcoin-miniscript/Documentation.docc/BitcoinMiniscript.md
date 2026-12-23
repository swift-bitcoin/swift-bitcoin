# ``BitcoinMiniscript``

@Metadata {
    @DisplayName("Bitcoin Miniscript")
    @TitleHeading("Swift Bitcoin framework")
}

_Miniscript_ is a language for writing (a subset of) Bitcoin Scripts in a structured way, enabling analysis, composition, generic signing and more. _BitcoinMiniscript_ implements the [Miniscript specification](https://bitcoin.sipa.be/miniscript/) ([BIP 379](https://github.com/bitcoin/bips/blob/master/bip-0379.md)) as a type-safe Swift DSL, as a `#miniscript` macro that checks Miniscript source at compile time, and as a parser for Miniscript strings.

## Overview

> Swift Bitcoin modules: [Swift Bitcoin][swiftbitcoin] | [Crypto][crypto] | [Base][base] | Miniscript | [Wallet][wallet] | [PSBT][psbt] | [Blockchain][blockchain] | [Transport][transport] | [RPC][rpc] | [Utility (bcutil)][bcutil] | [Node (bcnode)][bcnode]

The BOLT #3 received HTLC policy, written with the DSL:

```swift
import BitcoinBase
import BitcoinMiniscript

// Remote key: key1; Local key: key2; Revocation: key3
let exp = P2WSH.miniscript(AndOr(PK(key1), OrI(AndV(V∶PKH(key2), Hash160(paymentHash)), Older(1008)), PK(key3)))

#expect(exp.description == "andor(pk(\(key1Hex)),or_i(and_v(v:pkh(\(key2Hex)),hash160(\(paymentHashHex))),older(1008)),pk(\(key3Hex)))")

let asm = Script(exp.compiled).asm()
#expect(asm == "\(key1Hex) OP_CHECKSIG OP_NOTIF \(key3Hex) OP_CHECKSIG OP_ELSE OP_IF OP_DUP OP_HASH160 \(key2Hash) OP_EQUALVERIFY OP_CHECKSIGVERIFY OP_SIZE 32 OP_EQUALVERIFY OP_HASH160 \(paymentHashHex) OP_EQUAL OP_ELSE 1008 OP_CHECKSEQUENCEVERIFY OP_ENDIF OP_ENDIF")

#expect(exp.properties.type == .B)
#expect(exp.properties.mods.contains(.d))
#expect(exp.properties.k) // No timelock mixing
```

The same policy can be parsed from its string form with ``Miniscript``, which checks it against the full type system and compiles it to script operations:

```swift
let miniscript = try Miniscript(exp.description)
#expect(miniscript.evaluated == exp.compiled)
#expect(miniscript.properties == exp.properties)
```

## Type checking

Every Miniscript expression has a basic type (`B`, `K`, `V` or `W`) and a set of properties (`z`, `o`, `n`, `d`, `u`), and every fragment and wrapper places requirements on its arguments. For example `s:X` requires `X` to be `Bo`, and the first argument of `andor` must be `Bdu`.

In the DSL:

- **Basic types and argument requirements are checked at compile time.** Each basic type is a protocol (``ExpB``, ``ExpK``, ``ExpV``, ``ExpW``), and each property is a marker protocol (``ModZ``, ``ModO``, ``ModN``, ``ModD``, ``ModU``). An expression that breaks a requirement, such as `S∶Zero()` (`0` is not `o`), does not compile.
- **Every expression also reports its complete type and properties at runtime** through ``MiniscriptExp/properties``, using the same rules as the parser. This includes the "k" property (no mixing of height- and time-based timelocks within one satisfaction), which depends on argument values and so cannot be a compile-time check.
- **Some valid expressions need an explicit claim.** Swift allows only one conditional conformance per protocol, but some Miniscript rules give a property under one of several conditions: `and_v(X,Y)` is `o` if `X` is `z` and `Y` is `o`, *or* if `X` is `o` and `Y` is `z`. The DSL declares one condition as a conformance. For the others, ``VerifiedO``, ``VerifiedN`` and ``VerifiedD`` check the property when constructed and then provide the marker, without changing the Miniscript or the script:

```swift
// and_v(v:pk(key),0) is `o` because `v:pk(key)` is `o` and `0` is `z`.
let exp = P2WSH.miniscript(AndB(PK(key1), S∶(try VerifiedO(AndV(V∶PK(key2), Zero())))))
```

The compile-time markers are conservative: an expression never conforms to a marker for a property it does not have, and ``MiniscriptExp/properties`` is always the complete answer.

``Miniscript`` applies all checks at runtime and throws a ``ParseError`` for invalid input, including a top-level expression that is not of type `B`.

## Script context

Miniscript is defined for two script contexts, P2WSH (`wsh()` descriptors) and Tapscript (`tr()` descriptors), which differ in a few rules:

| | P2WSH | Tapscript |
| --- | --- | --- |
| Keys | 33-byte compressed | 32-byte x-only |
| `multi` | ✓ | — |
| `multi_a` | — | ✓ |
| `d:X` has `u` | — | ✓ |

In the DSL the context is part of every expression's type, ``MiniscriptExp/Context``, either ``P2WSH`` or ``Tapscript``. All subexpressions of a combinator must share it, so the rules above are checked at compile time: `multi` doesn't compile in a Tapscript expression, and `d:X` conforms to ``ModU`` only in Tapscript. Keys are encoded for the context automatically.

Leaves take the context as a generic parameter, which Swift infers from the rest of the expression. Name it on one leaf, or for the whole expression with ``ScriptContext/miniscript(_:)``:

```swift
let a = AndV(V∶Tapscript.PK(key1), OrD(PK(key2), Older(12960)))
let b = Tapscript.miniscript(AndV(V∶PK(key1), OrD(PK(key2), Older(12960))))
#expect(a.description == b.description)
```

When parsing, pass the context to ``Miniscript/init(_:context:allowRawKeyHashes:)``; it defaults to P2WSH.

## Wrappers

Wrappers are applied with the `∶` operator (U+2236 RATIO), written without spaces like Miniscript's colon: `V∶PK(key)` is `v:pk(key)`. Combined wrappers are single names, so `SC∶PK_K(key)` is `sc:pk_k(key)`. Combinations that can never type-check, such as `SV∶`, aren't provided.

## Thresholds

`thresh` is written like Miniscript, `Thresh(2, PK(key1), S∶PK(key2), SLN∶Older(144))`, for up to 20 subexpressions. For more, or to produce subexpressions in a loop, write them in a block, one per line:

```swift
let exp = Tapscript.miniscript(Thresh(3) {
    PK(key1)
    for key in cosigners { S∶PK(key) }
    SLN∶Older(144)
})
```

Both forms check at compile time that the first subexpression is `Bdu`, the rest are `Wdu`, and all share the script context, which leaves infer inside the block, loop bodies included.

The 20-subexpression limit exists because Swift's release compilers can't yet require every element of a parameter pack to share a script context. <doc:ThresholdsWithParameterPacks> shows what `thresh` would look like if they could.

## The miniscript macro

`#miniscript` takes Miniscript source and expands it, at compile time, to the DSL expression you would write by hand. Keys, hashes and numbers can be interpolated or written as hex and decimal literals:

```swift
let exp = #miniscript("and_v(v:pk(\(key1)),or_d(pk(\(key2)),older(12960)))")
#expect(exp is AndV<V_<PK<P2WSH>>, OrD<PK<P2WSH>, Older<P2WSH>>>)

let tap = #miniscript("and_v(v:multi_a(1,\(key1),\(key2)),pk(\(key1)))", context: .tapscript)
```

The source is type-checked with the same rules as ``Miniscript``, and an invalid expression is a compile error that names the problem, for example "Invalid Miniscript: 'multi' isn't available in this script context". Where an expression is valid only through a property the compile-time markers can't express, the expansion inserts the matching ``VerifiedO``, ``VerifiedN`` or ``VerifiedD``, which cannot fail there because the macro has already checked it.

The value has the type `any ExpB`, because Swift macros can't return a type inferred from their expansion. Cast it to recover the concrete type. The `k` of `thresh` and `multi` must be a literal, since it determines the expression's type; timelock values and keys may be interpolated, and a timelock value outside the valid range then stops the program when the expression is built.

Pass `checkSanity: true` to get compile-time warnings for the sanity issues the source alone decides: malleability, satisfactions without signatures, timelock mixing, and a key (or the same interpolated expression) used twice. Resource limits depend on the compiled script; check ``ExpB/sanityIssues`` for those. Swift doesn't compile code nested more than about 256 levels deep, so the macro refuses deeper expressions; parse those at run time with ``Miniscript``.

## Malleability and sanity

Valid Miniscript isn't necessarily safe to use as a spending policy. ``MiniscriptProperties`` also reports the malleability properties of the specification: `s` (every satisfaction needs a signature), `f` (every dissatisfaction does) and `e` (a unique unconditional dissatisfaction), and from them ``MiniscriptProperties/isNonMalleable``: whether a third party could change a satisfaction without the signers.

``ExpB/sanityIssues`` and ``Miniscript/sanityIssues`` apply the checks of Bitcoin Core's `IsSane`, and report each problem as a ``SanityIssue``:

- non-malleable, requires a signature, and no timelock mixing (`k`);
- no public key used twice;
- the resource limits of the script context: script size (3600 bytes in P2WSH), the 201-operation limit and 100 witness elements of P2WSH, and the stack limit of 1000 elements while the script runs.

```swift
let exp = P2WSH.miniscript(OrI(PK(key1), Older(144)))
#expect(exp.sanityIssues == [.noSignatureRequired]) // anyone can spend after 144 blocks
#expect(P2WSH.miniscript(OrD(PK(key1), AndV(V∶PK(key2), Older(144)))).isSane)
```

Resource limits use worst-case costs that follow the compiled script, as Bitcoin Core does, including that nobody can produce a hash dissatisfaction (a value known not to be the preimage).

## Analysis

``Miniscript/resources`` (and ``ExpB/resources``) gives the worst-case cost of spending: for the largest satisfaction and dissatisfaction, the number of witness elements, their size in bytes with signatures at their largest (as Bitcoin Core estimates fees), the stack size and the operation count. ``Miniscript/analysis`` adds the type and properties of every subexpression, and prints as a report:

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
let decoded = try Miniscript(decoding: Script(miniscript.evaluated), keys: [key1, key2])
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
#expect(lifted.at(sequence: 10).description == "pk(\(key2Hex))") // before 144 blocks, only key2
```

Lifting fails for expressions that mix timelocks or exceed the resource limits, whose conditions their scripts don't enforce.

<!-- links -->

[swiftbitcoin]: /documentation/swiftbitcoin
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
[policy]: https://bitcoin.sipa.be/miniscript/
