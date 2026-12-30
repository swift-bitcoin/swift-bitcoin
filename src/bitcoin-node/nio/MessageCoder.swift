#if Server // Requires swift-nio and friends, gated by the Server trait: unavailable on WebAssembly.
    import BitcoinCrypto
    import BitcoinTransport
    import NIOCore

    /// Bitcoin Message encoder/decoder.
    ///
    /// Peer input is untrusted: a message that breaks the framing rules makes `decode` throw a ``MessageCoder/Error``,
    /// which the channel's inbound stream rethrows so the connection can be closed. Nothing a peer sends traps.
    struct MessageCoder: ByteToMessageDecoder, MessageToByteEncoder {
        typealias InboundIn = ByteBuffer
        typealias InboundOut = NetworkMessage
        typealias OutboundIn = NetworkMessage
        typealias OutboundOut = ByteBuffer

        /// Creates a coder for the network whose messages start with `magicBytes`.
        init(magicBytes: UInt32) {
            // As sent: the low 4 bytes, little endian.
            self.magicBytes = magicBytes
        }

        /// The network's message start, which every inbound message has to begin with.
        let magicBytes: UInt32

        /// A message from a peer that breaks the framing rules. The peer should be disconnected.
        enum Error: Swift.Error, Equatable {
            /// The message doesn't start with this network's magic bytes.
            case wrongMagicBytes

            /// The header announces a payload larger than `NetworkMessage.maxPayloadSize`, 4,000,000 bytes.
            case payloadTooLarge

            /// The message could not be parsed.
            case malformedMessage

            /// The payload doesn't match the checksum in the header.
            case invalidChecksum
        }

        func decode(context: ChannelHandlerContext, buffer: inout ByteBuffer) throws -> DecodingState {
            // Check the header before waiting for, or allocating, the payload. As in Bitcoin Core, a peer on another
            // network is disconnected.
            guard let magic = buffer.getInteger(at: buffer.readerIndex, endianness: .little, as: UInt32.self) else {
                return .needMoreData
            }
            guard magic == magicBytes else {
                throw Error.wrongMagicBytes
            }
            guard
                let header = buffer.getBytes(at: buffer.readerIndex, length: NetworkMessage.headerSize),
                let payloadLength = NetworkMessage.payloadSize(inHeader: header)
            else {
                return .needMoreData
            }
            guard payloadLength <= NetworkMessage.maxPayloadSize else {
                throw Error.payloadTooLarge
            }

            let messageLength = NetworkMessage.headerSize + payloadLength
            guard let messageData = buffer.readBytes(length: messageLength) else {
                return .needMoreData
            }

            guard let message = try? NetworkMessage(messageData) else {
                throw Error.malformedMessage
            }
            guard message.hasValidChecksum else {
                throw Error.invalidChecksum
            }

            // call next handler
            context.fireChannelRead(wrapInboundOut(message))
            return .continue
        }

        // outbound
        func encode(data message: OutboundIn, out: inout ByteBuffer) throws {
            out.writeBytes(message.serialized)
        }
    }
#endif
