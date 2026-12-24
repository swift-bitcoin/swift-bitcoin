extension Array where Element == UInt8 {
    /// Creates an array by copying the bytes of `span`.
    package init(_ span: RawSpan) {
        // The bytes a `RawSpan` covers can be bound to any type: a span over an
        // `InlineArray<32, UInt8>` happens to be bound to `UInt8`, but one over a `UInt128`, a
        // tuple, or a struct isn't. Reading memory bound to one type through a typed pointer of
        // another is undefined behavior in Swift's memory model, even when the bit patterns are
        // what you expect, so no typed pointer is derived from the base address.
        //
        // `UnsafeRawBufferPointer` is already a `Collection` whose elements are `UInt8`, read with
        // raw loads, which are valid for memory bound to any type. `Array(pointer)` copies those
        // bytes directly, and an empty buffer simply produces an empty array. Covered by
        // `PolyfillTests` (`copyRawSpans` with 0, 1, 32 and 1,000 bytes, and `copiesASlice`).
        self = span.withUnsafeBytes { pointer in unsafe Array(pointer) }
    }

    /// Creates an array by copying the bytes written into `span`.
    ///
    /// Covered by `PolyfillTests` in the BitcoinBase tests.
    package init(_ span: borrowing OutputRawSpan) {
        self = [UInt8](span.bytes)
    }

    /// Allocates exactly `size` bytes, lets `initializer` append into them, then
    /// transfers ownership of the buffer to `[UInt8]` — no copy, no memset.
    package init<E: Error>(
        capacity size: Int,
        initializingWith initializer: (inout OutputRawSpan) throws(E) -> Void
    ) throws(E) {
        precondition(size >= 0, "size must be non-negative")
        guard size > 0 else {
            self = []
            return
        }

        var written = 0
        var caughtError: E?
        self = unsafe Array(unsafeUninitializedCapacity: size) { buffer, initializedCount in
            let raw = UnsafeMutableRawBufferPointer(buffer)
            var out = unsafe OutputRawSpan(buffer: raw, initializedCount: 0)
            do {
                try initializer(&out)
                written = unsafe out.finalize(for: raw)
                initializedCount = written
            } catch let error as E {
                initializedCount = unsafe out.finalize(for: raw)
                caughtError = error
            } catch {
                preconditionFailure()
            }
        }
        if let caughtError {
            throw caughtError
        }
        precondition(written == size, "declared \(size) bytes but wrote \(written)")
    }
}
