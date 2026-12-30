#if Server // Requires swift-nio/swift-lmdb (DB/Node/Chain functionality), gated by the Server trait: unavailable on WebAssembly.
    import Foundation
    import JSONRPC
    import NIOCore
    import NIOFoundationEssentialsCompat

    /// Client side request/response coder.
    struct RequestEncoder: MessageToByteEncoder {
        typealias OutboundIn = JSONRPCRequest
        typealias OutboundOut = ByteBuffer

        func encode(data request: JSONRPCRequest, out: inout ByteBuffer) throws {
            try out.writeJSONEncodable(request)
        }
    }
#endif
