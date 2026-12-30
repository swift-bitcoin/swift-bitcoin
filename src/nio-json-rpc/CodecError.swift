#if Server // Requires swift-nio, gated by the Server trait: unavailable on WebAssembly.
    public enum CodecError: Error {
        case badFraming
        case requestTooLarge
    }
#endif
