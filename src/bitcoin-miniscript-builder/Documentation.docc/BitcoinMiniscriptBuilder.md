# ``BitcoinMiniscriptBuilder``

@Metadata {
    @DisplayName("Bitcoin Miniscript Builder")
    @TitleHeading("Swift Bitcoin Module")
}

_BitcoinMiniscriptBuilder_ writes [Miniscript](https://bitcoin.sipa.be/miniscript/) as Swift: a type-safe DSL whose expressions are checked against the Miniscript type system at compile time, and a `#miniscript` macro that checks Miniscript source at compile time. It complements [BitcoinMiniscript][miniscript], which parses, analyzes and satisfies Miniscript: import both.

## Overview

> Modules: [Swift Bitcoin][swiftbitcoin] | [Crypto][crypto] | [Base][base] | [Miniscript][miniscript] | Miniscript Builder | [Wallet][wallet] | [PSBT][psbt] | [Blockchain][blockchain] | [Transport][transport] | [RPC][rpc] | [Utility (bcutil)][bcutil] | [Node (bcnode)][bcnode]

The BOLT #3 received HTLC policy, written with the DSL:

```swift
import BitcoinBase
import BitcoinMiniscript
import BitcoinMiniscriptBuilder

// Remote key: key1; Local key: key2; Revocation: key3
let exp = P2WSH.miniscript(AndOr(PK(key1), OrI(AndV(V∶PKH(key2), Hash160(paymentHash)), Older(1008)), PK(key3)))

#expect(exp.description == "andor(pk(\(key1Hex)),or_i(and_v(v:pkh(\(key2Hex)),hash160(\(paymentHashHex))),older(1008)),pk(\(key3Hex)))")
#expect(exp.properties.type == .B)

let miniscript = try Miniscript(exp.description)
#expect(miniscript.evaluated == exp.compiled)
#expect(miniscript.properties == exp.properties)
```

The module isn't part of the `Bitcoin` umbrella: its fragments include types named `SHA256`, `Hash256`, `RIPEMD160` and `Hash160`, like BitcoinCrypto's and BitcoinBase's hash types. Import it on its own, and where both are in scope, tell them apart with a module selector such as `BitcoinMiniscriptBuilder::SHA256`.

## Type checking

Every Miniscript expression has a basic type (`B`, `K`, `V` or `W`) and a set of properties (`z`, `o`, `n`, `d`, `u`), and every fragment and wrapper places requirements on its arguments. For example `s:X` requires `X` to be `Bo`, and the first argument of `andor` must be `Bdu`.

- **Basic types and argument requirements are checked at compile time.** Each basic type is a protocol (``ExpB``, ``ExpK``, ``ExpV``, ``ExpW``), and each property is a marker protocol (``ModZ``, ``ModO``, ``ModN``, ``ModD``, ``ModU``). An expression that breaks a requirement, such as `S∶Zero()` (`0` is not `o`), does not compile.
- **Every expression also reports its complete type and properties at runtime** through ``MiniscriptExp/properties``, using the same rules as the parser. This includes the "k" property (no mixing of height- and time-based timelocks within one satisfaction), which depends on argument values and so cannot be a compile-time check.
- **Some valid expressions need an explicit claim.** Swift allows only one conditional conformance per protocol, but some Miniscript rules give a property under one of several conditions: `and_v(X,Y)` is `o` if `X` is `z` and `Y` is `o`, *or* if `X` is `o` and `Y` is `z`. The DSL declares one condition as a conformance. For the others, ``VerifiedO``, ``VerifiedN`` and ``VerifiedD`` check the property when constructed and then provide the marker, without changing the Miniscript or the script:

```swift
// and_v(v:pk(key),0) is `o` because `v:pk(key)` is `o` and `0` is `z`.
let exp = P2WSH.miniscript(AndB(PK(key1), S∶(try VerifiedO(AndV(V∶PK(key2), Zero())))))
```

The compile-time markers are conservative: an expression never conforms to a marker for a property it does not have, and ``MiniscriptExp/properties`` is always the complete answer.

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

The source is type-checked with the same rules as [`Miniscript`](/documentation/bitcoinminiscript/miniscript), and an invalid expression is a compile error that names the problem, for example "Invalid Miniscript: 'multi' isn't available in this script context". Where an expression is valid only through a property the compile-time markers can't express, the expansion inserts the matching ``VerifiedO``, ``VerifiedN`` or ``VerifiedD``, which cannot fail there because the macro has already checked it.

The value has the type `any ExpB`, because Swift macros can't return a type inferred from their expansion. Cast it to recover the concrete type. The `k` of `thresh` and `multi` must be a literal, since it determines the expression's type; timelock values and keys may be interpolated, and a timelock value outside the valid range then stops the program when the expression is built.

Pass `checkSanity: true` to get compile-time warnings for the sanity issues the source alone decides: malleability, satisfactions without signatures, timelock mixing, and a key (or the same interpolated expression) used twice. Resource limits depend on the compiled script; check ``ExpB/sanityIssues`` for those. Swift doesn't compile code nested more than about 256 levels deep, so the macro refuses deeper expressions; parse those at run time with [`Miniscript`](/documentation/bitcoinminiscript/miniscript).

## Sanity, analysis and satisfaction

Expressions of type `B` have the same checks as [`Miniscript`](/documentation/bitcoinminiscript/miniscript): ``ExpB/sanityIssues`` and ``ExpB/isSane``, ``ExpB/resources``, and ``ExpB/satisfaction(using:allowMalleable:)``.

```swift
let exp = P2WSH.miniscript(OrI(PK(key1), Older(144)))
#expect(exp.sanityIssues == [.noSignatureRequired]) // anyone can spend after 144 blocks
#expect(P2WSH.miniscript(OrD(PK(key1), AndV(V∶PK(key2), Older(144)))).isSane)
```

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
