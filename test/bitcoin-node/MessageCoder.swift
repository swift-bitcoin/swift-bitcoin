#if Server // Exercises Server-trait (swift-nio et al.) functionality: unavailable on WebAssembly.
    import BitcoinCrypto
    import BitcoinTransport
    import Foundation
    import NIOCore
    import NIOEmbedded
    import Testing

    @testable import BitcoinNode

    @Suite("MessageCoder integration with EmbeddedChannel")
    struct MessageCoderTests {
        static let magicBytes: UInt32 = 0xD9B4_BEF9

        static func makeValidMessage(payload: [UInt8] = [1, 2, 3]) -> NetworkMessage {
            NetworkMessage(.version, payload: payload, magicBytes: magicBytes)
        }

        @Test("decode returns .needMoreData if not enough bytes")
        func decode_needMoreData() async throws {
            let channel = EmbeddedChannel()
            defer { _ = try? channel.finish() }
            try channel.pipeline.syncOperations.addHandler(
                ByteToMessageHandler(MessageCoder(magicBytes: Self.magicBytes)))
            var buffer = channel.allocator.buffer(capacity: 4)
            buffer.writeBytes([0, 1, 2]) // Less than message base size
            try channel.writeInbound(buffer)
            let msg = try channel.readInbound(as: NetworkMessage.self)
            #expect(msg == nil)
        }

        @Test("decode decodes a valid message and fires it")
        func decode_validMessage() async throws {
            let msg = Self.makeValidMessage()
            let channel = EmbeddedChannel()
            defer { _ = try? channel.finish() }
            try channel.pipeline.syncOperations.addHandler(
                ByteToMessageHandler(MessageCoder(magicBytes: Self.magicBytes)))
            var buffer = channel.allocator.buffer(capacity: msg.serialized.count)
            buffer.writeBytes(msg.serialized)
            try channel.writeInbound(buffer)
            let output = try channel.readInbound(as: NetworkMessage.self)
            #expect(output == msg)
        }

        @Test("encode outputs correct bytes for a message")
        func encode_message() async throws {
            let msg = Self.makeValidMessage()
            let channel = EmbeddedChannel()
            defer { _ = try? channel.finish() }
            try channel.pipeline.syncOperations.addHandler(
                MessageToByteHandler(MessageCoder(magicBytes: Self.magicBytes)))
            try channel.writeOutbound(msg)
            var written = try channel.readOutbound(as: ByteBuffer.self)
            #expect(written?.readableBytes == msg.serialized.count)
            let bytes = written?.readBytes(length: msg.serialized.count)
            #expect((bytes ?? []) == msg.serialized)
        }

        @Test("decode handles malformed message gracefully")
        func decode_malformedMessage() async throws {
            let msg = Self.makeValidMessage(payload: [1, 2, 3])
            var data = msg.serialized
            data.removeLast(2) // Corrupt/truncate
            let channel = EmbeddedChannel()
            defer { _ = try? channel.finish() }
            try channel.pipeline.syncOperations.addHandler(
                ByteToMessageHandler(MessageCoder(magicBytes: Self.magicBytes)))
            var buffer = channel.allocator.buffer(capacity: data.count)
            buffer.writeBytes(data)
            try channel.writeInbound(buffer)
            let output = try channel.readInbound(as: NetworkMessage.self)
            #expect(output == nil)
        }

        /// A header whose payload length field says `payloadLength`, with no payload after it.
        static func header(payloadLength: UInt32) -> [UInt8] {
            var data = Array(Self.makeValidMessage().serialized.prefix(NetworkMessage.headerSize))
            for i in 0..<4 {
                data[NetworkMessage.payloadSizeStartIndex + i] = UInt8(truncatingIfNeeded: payloadLength >> (8 * i))
            }
            return data
        }

        // Regression test for TODO-088: a bad checksum used to call fatalError() and take the whole node down.
        @Test("decode throws on a bad checksum")
        func decode_invalidChecksum() async throws {
            var data = Self.makeValidMessage().serialized
            data[NetworkMessage.payloadSizeEndIndex] ^= 0xff // First checksum byte
            let channel = EmbeddedChannel()
            defer { _ = try? channel.finish() }
            try channel.pipeline.syncOperations.addHandler(
                ByteToMessageHandler(MessageCoder(magicBytes: Self.magicBytes)))
            var buffer = channel.allocator.buffer(capacity: data.count)
            buffer.writeBytes(data)
            #expect(throws: MessageCoder.Error.invalidChecksum) {
                try channel.writeInbound(buffer)
            }
            #expect(try channel.readInbound(as: NetworkMessage.self) == nil)
        }

        @Test("decode throws on another network's magic bytes, before any payload arrives")
        func decode_wrongMagicBytes() async throws {
            // A valid testnet4 message, header only, to a mainnet coder.
            let data = Array(
                NetworkMessage(.version, payload: [1, 2, 3], magicBytes: 0x283f_161c).serialized.prefix(20))
            let channel = EmbeddedChannel()
            defer { _ = try? channel.finish() }
            try channel.pipeline.syncOperations.addHandler(
                ByteToMessageHandler(MessageCoder(magicBytes: Self.magicBytes)))
            var buffer = channel.allocator.buffer(capacity: data.count)
            buffer.writeBytes(data)
            #expect(throws: MessageCoder.Error.wrongMagicBytes) {
                try channel.writeInbound(buffer)
            }
        }

        @Test("decode throws on a payload length over the limit, before any payload arrives")
        func decode_payloadTooLarge() async throws {
            for payloadLength in [UInt32(NetworkMessage.maxPayloadSize) + 1, .max] {
                let data = Self.header(payloadLength: payloadLength)
                let channel = EmbeddedChannel()
                defer { _ = try? channel.finish() }
                try channel.pipeline.syncOperations.addHandler(
                    ByteToMessageHandler(MessageCoder(magicBytes: Self.magicBytes)))
                var buffer = channel.allocator.buffer(capacity: data.count)
                buffer.writeBytes(data)
                #expect(throws: MessageCoder.Error.payloadTooLarge) {
                    try channel.writeInbound(buffer)
                }
            }
        }

        @Test("decode waits for a payload at exactly the limit")
        func decode_payloadAtLimit() async throws {
            let data = Self.header(payloadLength: UInt32(NetworkMessage.maxPayloadSize))
            let channel = EmbeddedChannel()
            defer { _ = try? channel.finish() }
            try channel.pipeline.syncOperations.addHandler(
                ByteToMessageHandler(MessageCoder(magicBytes: Self.magicBytes)))
            var buffer = channel.allocator.buffer(capacity: data.count)
            buffer.writeBytes(data)
            try channel.writeInbound(buffer)
            #expect(try channel.readInbound(as: NetworkMessage.self) == nil)
        }

        @Test("a decoding error reaches the async inbound stream as a MessageCoder.Error")
        func decode_errorReachesAsyncStream() async throws {
            // P2PService and P2PClient catch `MessageCoder.Error` from the inbound stream to drop just that peer.
            var data = Self.makeValidMessage().serialized
            data[NetworkMessage.payloadSizeEndIndex] ^= 0xff
            let channel = NIOAsyncTestingChannel()
            let asyncChannel = try await channel.testingEventLoop.executeInContext {
                try channel.pipeline.syncOperations.addHandler(
                    ByteToMessageHandler(MessageCoder(magicBytes: Self.magicBytes)))
                return try NIOAsyncChannel<NetworkMessage, NetworkMessage>(wrappingChannelSynchronously: channel)
            }
            var buffer = channel.allocator.buffer(capacity: data.count)
            buffer.writeBytes(data)
            // The error is also rethrown here; what matters is that it reaches the stream.
            _ = try? await channel.writeInbound(buffer)
            await #expect(throws: MessageCoder.Error.invalidChecksum) {
                try await asyncChannel.executeThenClose { inbound, _ in
                    for try await _ in inbound {}
                }
            }
        }
    }
#endif
