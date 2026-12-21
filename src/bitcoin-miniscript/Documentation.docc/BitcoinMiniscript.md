# ``BitcoinMiniscript``

@Metadata {
    @DisplayName("Bitcoin Miniscript")
    @TitleHeading("Swift Bitcoin framework")
}

_Miniscript_ is a language for writing (a subset of) Bitcoin Scripts in a structured way, enabling analysis, composition, generic signing and more. _BitcoinMiniscript_ implements the [Miniscript specification](https://bitcoin.sipa.be/miniscript/) ([BIP 379](https://github.com/bitcoin/bips/blob/master/bip-0379.md)) as a type-safe Swift DSL and as a parser for Miniscript strings.

## Overview

> Swift Bitcoin modules: [Bitcoin (umbrella)][bitcoin] | [Crypto][crypto] | [Base][base] | Miniscript | [Wallet][wallet] | [PSBT][psbt] | [Blockchain][blockchain] | [Transport][transport] | [RPC][rpc] | [Utility (bcutil)][bcutil] | [Node (bcnode)][bcnode]

The BOLT #3 received HTLC policy, written with the DSL:

```swift
import BitcoinBase
import BitcoinMiniscript

// Remote key: key1; Local key: key2; Revocation: key3
let exp = P2WSH.miniscript(AndOr(PK(key1), OrI(AndV(V ¦ PKH(key2), Hash160(paymentHash)), Older(1008)), PK(key3)))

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

- **Basic types and argument requirements are checked at compile time.** Each basic type is a protocol (``ExpB``, ``ExpK``, ``ExpV``, ``ExpW``), and each property is a marker protocol (``ModZ``, ``ModO``, ``ModN``, ``ModD``, ``ModU``). An expression that breaks a requirement, such as `S ¦ Zero()` (`0` is not `o`), does not compile.
- **Every expression also reports its complete type and properties at runtime** through ``MiniscriptExp/properties``, using the same rules as the parser. This includes the "k" property (no mixing of height- and time-based timelocks within one satisfaction), which depends on argument values and so cannot be a compile-time check.
- **Some valid expressions need an explicit claim.** Swift allows only one conditional conformance per protocol, but some Miniscript rules give a property under one of several conditions: `and_v(X,Y)` is `o` if `X` is `z` and `Y` is `o`, *or* if `X` is `o` and `Y` is `z`. The DSL declares one condition as a conformance. For the others, ``VerifiedO``, ``VerifiedN`` and ``VerifiedD`` check the property when constructed and then provide the marker, without changing the Miniscript or the script:

```swift
// and_v(v:pk(key),0) is `o` because `v:pk(key)` is `o` and `0` is `z`.
let exp = P2WSH.miniscript(AndB(PK(key1), S ¦ (try VerifiedO(AndV(V ¦ PK(key2), Zero())))))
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
let a = AndV(V ¦ Tapscript.PK(key1), OrD(PK(key2), Older(12960)))
let b = Tapscript.miniscript(AndV(V ¦ PK(key1), OrD(PK(key2), Older(12960))))
#expect(a.description == b.description)
```

When parsing, pass the context to ``Miniscript/init(_:context:)``; it defaults to P2WSH.

Malleability analysis and the resource limits of the "sane" checks are not implemented yet.

<!-- links -->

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
