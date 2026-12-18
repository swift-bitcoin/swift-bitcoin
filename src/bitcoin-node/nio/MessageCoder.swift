import BinaryParsing
import BitcoinCrypto
import BitcoinTransport
import NIOCore
import NIOFoundationCompat

/// Bitcoin Message encoder/decoder.
struct MessageCoder: ByteToMessageDecoder, MessageToByteEncoder {
    typealias InboundIn = ByteBuffer
    typealias InboundOut = NetworkMessage
    typealias OutboundIn = NetworkMessage
    typealias OutboundOut = ByteBuffer

    func decode(context: ChannelHandlerContext, buffer: inout ByteBuffer) throws -> DecodingState {
        guard buffer.readableBytes >= NetworkMessage.payloadSizeEndIndex else {
            return .needMoreData
        }

        let peek = buffer.readableBytesView.dropFirst(NetworkMessage.payloadSizeStartIndex)
        let payloadLength = try Int(
            peek.withParserSpanIfAvailable { input in
                try UInt32(parsingLittleEndian: &input)
            }!)

        let messageLength = NetworkMessage.baseSize + payloadLength
        guard let messageData = buffer.readBytes(length: messageLength) else {
            return .needMoreData
        }

        guard let message = try? NetworkMessage(messageData) else {
            print("Malformed message")
            // TODO-088: Throw coder errors instead of fatalError
            return .continue
        }
        guard message.isChecksumOk else {
            fatalError() // TODO-088: Throw coder errors instead of fatalError
            // context.fireErrorCaught(T##error: Error##Error)
        }

        // call next handler
        context.fireChannelRead(wrapInboundOut(message))
        return .continue
    }

    // outbound
    func encode(data message: OutboundIn, out: inout ByteBuffer) throws {
        out.writeBytes(message.data)
    }
}
