import BitcoinCrypto
import BitcoinTransport
import NIOCore
import NIOFoundationCompat

/// Bitcoin Message encoder/decoder.
///
/// Peer input is untrusted: a message that breaks the framing rules makes `decode` throw a ``MessageCoder/Error``,
/// which the channel's inbound stream rethrows so the connection can be closed. Nothing a peer sends traps.
struct MessageCoder: ByteToMessageDecoder, MessageToByteEncoder {
    typealias InboundIn = ByteBuffer
    typealias InboundOut = NetworkMessage
    typealias OutboundIn = NetworkMessage
    typealias OutboundOut = ByteBuffer

    /// A message from a peer that breaks the framing rules. The peer should be disconnected.
    enum Error: Swift.Error, Equatable {
        /// The header announces a payload larger than ``NetworkMessage/maxPayloadSize``.
        case payloadTooLarge

        /// The message could not be parsed.
        case malformedMessage

        /// The payload doesn't match the checksum in the header.
        case invalidChecksum
    }

    func decode(context: ChannelHandlerContext, buffer: inout ByteBuffer) throws -> DecodingState {
        guard
            let payloadLength = buffer.getInteger(
                at: buffer.readerIndex + NetworkMessage.payloadSizeStartIndex, endianness: .little, as: UInt32.self)
        else {
            return .needMoreData
        }

        // Check the announced length before waiting for, or allocating, the payload.
        guard payloadLength <= NetworkMessage.maxPayloadSize else {
            throw Error.payloadTooLarge
        }

        let messageLength = NetworkMessage.baseSize + Int(payloadLength)
        guard let messageData = buffer.readBytes(length: messageLength) else {
            return .needMoreData
        }

        guard let message = try? NetworkMessage(messageData) else {
            throw Error.malformedMessage
        }
        guard message.isChecksumOk else {
            throw Error.invalidChecksum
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
