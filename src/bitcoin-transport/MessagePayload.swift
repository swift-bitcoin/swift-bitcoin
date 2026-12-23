public import struct BitcoinBase.Block
public import enum BitcoinBase.DeserializationError
public import struct BitcoinBase.Transaction

/// The payload of a message of the peer-to-peer protocol: what a ``NetworkMessage`` with the payload's ``command``
/// carries.
///
/// Wrap a payload in a message for a network with ``NetworkMessage/init(_:magicBytes:)``, and read it back with
/// ``NetworkMessage/decodedPayload(as:)``:
///
/// ```swift
/// let message = NetworkMessage(PingMessage(), magicBytes: NodeNetwork.mainnet.magicBytes)
/// let ping = try message.decodedPayload(as: PingMessage.self)
/// ```
///
/// The messages without a payload, such as `verack`, `sendheaders` or `wtxidrelay`, have no payload type: create
/// them with ``NetworkMessage/init(_:payload:magicBytes:)`` and an empty payload.
public protocol MessagePayload: Equatable, Sendable {
    /// The command of the messages that carry this payload.
    static var command: MessageCommand { get }

    /// Creates a payload from its serialization.
    ///
    /// - Throws: `DeserializationError` unless `bytes` hold one payload and nothing more, within the
    ///   limits the protocol sets, such as the number of items in a message.
    init(_ bytes: some Collection<UInt8>) throws(DeserializationError)

    /// The payload's serialization, as it goes in a ``NetworkMessage``.
    var serialized: [UInt8] { get }
}

extension Block: MessagePayload {
    /// ``MessageCommand/block``: a `block` message carries a whole block.
    public static var command: MessageCommand { .block }
}

extension Transaction: MessagePayload {
    /// ``MessageCommand/tx``: a `tx` message carries a transaction, with its witness data if it has any.
    public static var command: MessageCommand { .tx }
}
