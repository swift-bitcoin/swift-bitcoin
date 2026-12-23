package import class AsyncAlgorithms.AsyncChannel

extension AsyncChannel {
    /// A stream of the elements sent on the channel from now on, for a subscriber.
    ///
    /// The stream buffers elements, so a sender waits only for the forwarding, not for the subscriber. It finishes
    /// when the channel does.
    ///
    /// - Parameter onTermination: What to do when the subscriber stops listening or the channel finishes, such as
    ///   unsubscribing the channel.
    package func stream(onTermination: @escaping @Sendable () async -> Void) -> AsyncStream<Element> {
        let (stream, continuation) = AsyncStream<Element>.makeStream()
        let forwarding = Task {
            for await element in self {
                continuation.yield(element)
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in
            forwarding.cancel()
            Task { await onTermination() }
        }
        return stream
    }
}
