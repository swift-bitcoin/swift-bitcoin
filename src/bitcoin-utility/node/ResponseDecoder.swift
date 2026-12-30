#if Server // Requires swift-nio/swift-lmdb (DB/Node/Chain functionality), gated by the Server trait: unavailable on WebAssembly.
    import Foundation
    import JSONRPC
    import NIOCore
    import NIOFoundationEssentialsCompat

    /// Client side request/response coder.
    struct ResponseDecoder: ByteToMessageDecoder {
        typealias InboundIn = ByteBuffer
        typealias InboundOut = JSONRPCResponse

        let method: String

        func decode(context: ChannelHandlerContext, buffer: inout ByteBuffer) throws -> DecodingState {
            guard buffer.readableBytes > 0 else {
                // TODO-085: Investigate zero-length RPC decoder callbacks
                return .needMoreData
            }

            let decoder = JSONDecoder()
            decoder.userInfo[.method] = method
            let decodable = try buffer.readJSONDecodable(
                JSONRPCResponse.self, decoder: decoder, length: buffer.readableBytes)!
            context.fireChannelRead(wrapInboundOut(decodable))
            return .continue
        }
    }
#endif
