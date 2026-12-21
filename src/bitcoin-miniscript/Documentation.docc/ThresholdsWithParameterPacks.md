# Thresholds with parameter packs

How `thresh` could take any number of subexpressions without generated overloads, if Swift's release compilers allowed same-element requirements on parameter packs.

## Overview

`Thresh(2, PK(key1), S∶PK(key2), SLN∶Older(144))` has to check three things at compile time: the first subexpression is `Bdu`, every other one is `Wdu`, and all of them share one script context. A parameter pack, `each Rest`, expresses the first two directly. The third needs a *same-element requirement*, which ties a member of every pack element to one type:

```swift
where repeat (each Rest).Context == First.Context
```

Swift accepts that requirement only with the experimental feature `SameElementRequirements`. Release compilers refuse to enable it, with "experimental feature 'SameElementRequirements' cannot be enabled in production compiler". We tried it for this package with Swift 6.4.4 and only development snapshots accept it.

Without the feature, a pack can't promise that its elements share a context, and checking at run time would let a P2WSH subexpression into a Tapscript `thresh`. So the package uses the next best thing:

- `ThreshArities.swift`: 20 overloads, `Thresh(k, x1)` through `Thresh(k, x1, …, x20)`. The `generate-miniscript-wrapper-mashups` plugin writes them, with one `Xi.Context == X1.Context` requirement for each argument.
- ``ThreshFirst`` and ``ThreshNext``, which nest one level per subexpression and carry the context through ``ThreshSubexpressions/Context``.
- ``ThreshBuilder``, the block form, for more than 20 subexpressions or for subexpressions produced in a `for` loop.

## The design

If the feature reaches release compilers, one more ``ThreshSubexpressions`` type would hold the whole list as a pack:

```swift
/// The subexpressions of a `Thresh_` as a parameter pack: one `Bdu` expression followed by any number of `Wdu`
/// expressions, all in its script context.
public struct ThreshPack<First: ExpB & ModD & ModU, each Rest: ExpW & ModD & ModU>: ThreshSubexpressions
where repeat (each Rest).Context == First.Context {
    public typealias Context = First.Context

    public init(_ first: First, _ rest: repeat each Rest) {
        self.first = first
        self.rest = (repeat each rest)
    }

    let first: First
    let rest: (repeat each Rest)

    public var subexpressions: [any MiniscriptExp] {
        var xs: [any MiniscriptExp] = [first]
        for x in repeat each rest { xs.append(x) }
        return xs
    }
}

/// `thresh` is `z` when every subexpression is.
extension ThreshPack: ThreshSubexpressionsZ where First: ModZ, repeat each Rest: ModZ {}
```

A single function would then replace the 20 overloads:

```swift
/// The Miniscript fragment `thresh(k,X1,...,Xn)`.
/// - Precondition: `1 ≤ k ≤ n`.
public func Thresh<First: ExpB & ModD & ModU, each Rest: ExpW & ModD & ModU>(
    _ k: Int, _ first: First, _ rest: repeat each Rest
) -> Thresh_<First.Context, ThreshPack<First, repeat each Rest>>
where repeat (each Rest).Context == First.Context {
    Thresh_(k, ThreshPack(first, repeat each rest))
}
```

``Thresh_`` itself wouldn't change: it is already generic over its ``ThreshSubexpressions``, and its script, description and properties come from ``ThreshSubexpressions/subexpressions``. Call sites wouldn't change either.

### What it would change

- `ThreshArities.swift` and the plugin's `thresh` generator would go away.
- The 20-subexpression limit on the call form would go away.
- The types would be flat: `ThreshPack<PK<P2WSH>, S_<PK<P2WSH>>, S_<L_<N_<Older<P2WSH>>>>>` rather than `ThreshNext<ThreshNext<ThreshFirst<PK<P2WSH>>, S_<PK<P2WSH>>>, S_<L_<N_<Older<P2WSH>>>>>`, which nests one level deeper for each subexpression. That makes compiler errors and type signatures easier to read.

### What it wouldn't change

- The block form and ``ThreshBuilder`` would stay. A `for` loop produces an array of one type, not a pack, so it still needs ``ThreshEach``.
- The compile-time checks, and the diagnostics for wrong types, would stay the same.

### Open questions

None of the code in this article has been compiled, because no release compiler can build it. With a development snapshot (`swiftly install main-snapshot`), check:

- that `repeat each Rest: ModZ` works as a conditional conformance on a variadic generic type;
- that leaf expressions, which are generic over their context, still infer it through `(each Rest).Context == First.Context`. In the overloads, each `Xi.Context == X1.Context` requirement drives that inference;
- that type-checking time stays low for long lists, compared with the overloads, which the compiler has to try one by one.

## Enabling it

Add the feature to the BitcoinMiniscript target in `Package.swift`:

```swift
swiftSettings: swiftSettings + [.enableExperimentalFeature("SameElementRequirements")]
```

Then add `ThreshPack` and the variadic `Thresh`, and remove `ThreshArities.swift` and its generator.
