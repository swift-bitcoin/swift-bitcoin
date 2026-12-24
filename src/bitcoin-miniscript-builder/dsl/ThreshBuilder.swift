/// The subexpressions of a ``Thresh_``, in order: a `Bdu` expression followed by any number of `Wdu` expressions, all
/// in the same script context.
///
/// You don't build these directly: ``ThreshBuilder`` and the `Thresh(k, x1, …)` functions do.
public protocol ThreshSubexpressions: Sendable {
    /// The script context all the subexpressions share.
    associatedtype Context: ScriptContext
    /// The subexpressions, in order.
    var subexpressions: [any MiniscriptExp] { get }
}

/// Subexpressions that are all `z`, which makes their ``Thresh_`` `z`.
public protocol ThreshSubexpressionsZ: ThreshSubexpressions {}

/// The first subexpression of a ``Thresh_``.
public struct ThreshFirst<X: ExpB & ModD & ModU>: ThreshSubexpressions {
    public typealias Context = X.Context
    /// Starts the subexpressions with `x`.
    public init(_ x: X) { self.x = x }
    let x: X
    public var subexpressions: [any MiniscriptExp] { [x] }
}

extension ThreshFirst: ThreshSubexpressionsZ where X: ModZ {}

/// The subexpressions of a ``Thresh_`` followed by one more.
public struct ThreshNext<Previous: ThreshSubexpressions, X: ExpW & ModD & ModU>: ThreshSubexpressions
where X.Context == Previous.Context {
    public typealias Context = Previous.Context
    /// Appends `x` to `previous`.
    public init(_ previous: Previous, _ x: X) {
        self.previous = previous
        self.x = x
    }
    let previous: Previous
    let x: X
    public var subexpressions: [any MiniscriptExp] { previous.subexpressions + [x] }
}

extension ThreshNext: ThreshSubexpressionsZ where Previous: ThreshSubexpressionsZ, X: ModZ {}

/// The subexpressions of a ``Thresh_`` followed by any number of subexpressions of one type, from a `for` loop.
public struct ThreshEach<Previous: ThreshSubexpressions, X: ExpW & ModD & ModU>: ThreshSubexpressions
where X.Context == Previous.Context {
    public typealias Context = Previous.Context
    /// Appends `xs` to `previous`.
    public init(_ previous: Previous, _ xs: [X]) {
        self.previous = previous
        self.xs = xs
    }
    let previous: Previous
    let xs: [X]
    public var subexpressions: [any MiniscriptExp] { previous.subexpressions + xs }
}

extension ThreshEach: ThreshSubexpressionsZ where Previous: ThreshSubexpressionsZ, X: ModZ {}

/// Builds the subexpressions of `thresh` from a block, one per line, as in `Thresh(k) { … }`.
///
/// The first line must be a `Bdu` expression and every following line a `Wdu` expression. A `for` loop may produce any
/// number of `Wdu` expressions of one type; its body is a single expression.
///
/// The builder is generic over the script context, so every line, loop bodies included, is checked against it, and
/// leaves infer it from the rest of the expression just as they do outside the block.
@resultBuilder
public enum ThreshBuilder<Context: ScriptContext> {
    /// Accepts a `Bdu` line.
    public static func buildExpression<X: ExpB & ModD & ModU>(_ x: X) -> X where X.Context == Context { x }

    /// Accepts a `Wdu` line.
    public static func buildExpression<X: ExpW & ModD & ModU>(_ x: X) -> X where X.Context == Context { x }

    /// Starts the subexpressions with the first line, which must be `Bdu`.
    public static func buildPartialBlock<X: ExpB & ModD & ModU>(first x: X) -> ThreshFirst<X> {
        ThreshFirst(x)
    }

    /// The body of a `for` loop.
    public static func buildPartialBlock<X: ExpW & ModD & ModU>(first x: X) -> X { x }

    /// Appends the next line, which must be `Wdu`.
    public static func buildPartialBlock<Previous: ThreshSubexpressions, X: ExpW & ModD & ModU>(
        accumulated previous: Previous, next x: X
    ) -> ThreshNext<Previous, X> where X.Context == Previous.Context {
        ThreshNext(previous, x)
    }

    /// Collects the iterations of a `for` loop.
    public static func buildArray<X: ExpW & ModD & ModU>(_ xs: [X]) -> [X] { xs }

    /// Appends the lines of a `for` loop.
    public static func buildPartialBlock<Previous: ThreshSubexpressions, X: ExpW & ModD & ModU>(
        accumulated previous: Previous, next xs: [X]
    ) -> ThreshEach<Previous, X> where X.Context == Previous.Context {
        ThreshEach(previous, xs)
    }

    // Lines of the wrong type would otherwise make Swift give up on the builder and report the closure itself as
    // the wrong type. These overloads are only chosen when nothing else fits, and say what is wrong instead; their
    // result type fits, so their message is the only error.

    @available(*, unavailable, message: "thresh subexpressions must have properties d and u")
    public static func buildExpression<X: MiniscriptExp>(_ x: X) -> X where X.Context == Context { x }

    @available(
        *, unavailable,
        message: "every thresh subexpression after the first must be of type W: wrap it with s: or a:, as in S∶PK(key)"
    )
    public static func buildPartialBlock<Previous: ThreshSubexpressions, X: ExpBKV>(
        accumulated previous: Previous, next x: X
    ) -> ThreshInvalid<Context> where X.Context == Context { ThreshInvalid() }

    @available(
        *, unavailable, message: "thresh subexpressions after the first must be of type W with properties d and u"
    )
    public static func buildPartialBlock<Previous: ThreshSubexpressions, X: MiniscriptExp>(
        accumulated previous: Previous, next x: X
    ) -> ThreshInvalid<Context> where X.Context == Context { ThreshInvalid() }

    @available(*, unavailable, message: "the first thresh subexpression must be of type B with properties d and u")
    public static func buildPartialBlock<X: MiniscriptExp>(first x: X) -> ThreshInvalid<Context>
    where X.Context == Context { ThreshInvalid() }

    @available(*, unavailable, message: "the first thresh subexpression must be of type B")
    public static func buildPartialBlock<Previous: ExpW, X: MiniscriptExp>(accumulated previous: Previous, next x: X)
        -> ThreshInvalid<Context>
    { ThreshInvalid() }
}

/// The result of the unavailable ``ThreshBuilder`` overloads, which only exist to report mistakes; never built.
@_documentation(visibility: private)
public struct ThreshInvalid<Context: ScriptContext>: ThreshSubexpressions {
    public var subexpressions: [any MiniscriptExp] { [] }
}
