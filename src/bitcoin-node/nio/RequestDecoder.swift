#if Server // Requires swift-nio and friends, gated by the Server trait: unavailable on WebAssembly.
    import Foundation
    import JSONRPC
    import NIOCore
    import NIOFoundationEssentialsCompat

    /// Server side response/request coder.
    struct RequestDecoder: ByteToMessageDecoder, Sendable {
        typealias InboundIn = ByteBuffer
        typealias InboundOut = JSONRPCRequest

        func decode(context: ChannelHandlerContext, buffer: inout ByteBuffer) throws -> DecodingState {
            guard buffer.readableBytes > 0 else {
                // TODO-085: Investigate zero-length RPC decoder callbacks
                return .needMoreData
            }

            let decodable = try buffer.readJSONDecodable(InboundOut.self, length: buffer.readableBytes)!
            context.fireChannelRead(wrapInboundOut(decodable))
            return .continue
        }
    }
#endif
