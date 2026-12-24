package import struct BinaryParsing.ParserSpan
package import typealias BitcoinCrypto.BinaryCodable
package import struct BitcoinCrypto.BinarySizeCounter

/// The command of a message of the peer-to-peer protocol, which says what its payload is.
///
/// A ``NetworkMessage``'s header holds its command as ASCII, padded with zeros to 12 bytes; the raw value is that
/// name. Commands this implementation doesn't know are read as ``unknown``.
///
/// For the protocol's messages, see the [Bitcoin protocol documentation][protocol] and the BIPs each command links to.
///
/// [protocol]: https://en.bitcoin.it/wiki/Protocol_documentation
public enum MessageCommand: String, Sendable {
    // MARK: Handshake

    /// The first message each side of a connection sends: its protocol version, services, best height and more.
    ///
    /// The payload is a ``VersionMessage``. A node acknowledges it with ``verack``.
    case version

    /// Acknowledges a peer's ``version`` message. It has no payload.
    ///
    /// Once both sides have sent theirs, the handshake is complete.
    case verack

    /// Says that the sender wants transactions announced by their witness transaction IDs ([BIP339]). It has no
    /// payload and is sent between ``version`` and ``verack``.
    ///
    /// [BIP339]: https://github.com/bitcoin/bips/blob/master/bip-0339.mediawiki
    case wtxidrelay

    /// Says that the sender wants addresses in ``addrv2`` messages ([BIP155]). It has no payload and is sent between
    /// ``version`` and ``verack``.
    ///
    /// [BIP155]: https://github.com/bitcoin/bips/blob/master/bip-0155.mediawiki
    case sendaddrv2

    // MARK: Keeping the connection

    /// Checks that the connection is alive. The payload is a ``PingMessage``, which the peer answers with ``pong``.
    case ping

    /// Answers a ``ping``. The payload is a ``PongMessage`` with the ping's nonce.
    case pong

    /// Asks the peer not to announce transactions below a fee rate ([BIP133]). The payload is a ``FeeFilterMessage``.
    ///
    /// [BIP133]: https://github.com/bitcoin/bips/blob/master/bip-0133.mediawiki
    case feefilter

    // MARK: Addresses

    /// Announces addresses of nodes, in the original format. Not supported: see ``addrv2``.
    case addr

    /// Asks the peer for addresses of nodes it knows. It has no payload. Not supported.
    case getaddr

    /// Announces addresses of nodes, of any network ([BIP155]). The payload is an ``AddrV2Message``.
    ///
    /// [BIP155]: https://github.com/bitcoin/bips/blob/master/bip-0155.mediawiki
    case addrv2

    // MARK: Headers

    /// Asks for the headers of the blocks after the last block of a locator that the peer has. The payload is a
    /// ``GetHeadersMessage``, which the peer answers with ``headers``.
    case getheaders

    /// Sends block headers, in answer to ``getheaders`` or to announce new blocks. The payload is a
    /// ``HeadersMessage``.
    case headers

    /// Says that the sender wants new blocks announced with ``headers`` rather than ``inv`` ([BIP130]). It has no
    /// payload.
    ///
    /// [BIP130]: https://github.com/bitcoin/bips/blob/master/bip-0130.mediawiki
    case sendheaders

    /// Asks for the hashes of the blocks after a locator, as ``inv``. Not supported: see ``getheaders``.
    case getblocks

    // MARK: Inventory

    /// Announces transactions or blocks that the sender has. The payload is an ``InventoryMessage``.
    case inv

    /// Asks for transactions or blocks, usually ones a peer announced. The payload is a ``GetDataMessage``, which
    /// the peer answers with ``tx``, ``block``, ``cmpctblock`` or ``notfound`` messages.
    case getdata

    /// Says that requested transactions or blocks aren't available. The payload is a ``NotFoundMessage``.
    case notfound

    /// Sends a transaction. The payload is a `Transaction`, with its witness data if it has any.
    case tx

    /// Sends a block. The payload is a `Block`.
    case block

    // MARK: Compact blocks

    /// Says whether, and in which version, the sender wants blocks announced as compact blocks ([BIP152]). The
    /// payload is a ``SendCompactMessage``.
    ///
    /// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
    case sendcmpct

    /// Sends a block as its header and the short IDs of its transactions ([BIP152]). The payload is a
    /// ``CompactBlockMessage``.
    ///
    /// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
    case cmpctblock

    /// Asks for transactions of a compact block that the receiver doesn't have ([BIP152]). The payload is a
    /// ``GetBlockTransactionsMessage``, which the peer answers with ``blocktxn``.
    ///
    /// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
    case getblocktxn

    /// Sends transactions of a block, in answer to ``getblocktxn`` ([BIP152]). The payload is a
    /// ``BlockTransactionsMessage``.
    ///
    /// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
    case blocktxn

    /// A command this implementation doesn't know. Nodes ignore such messages, so new commands can be added.
    case unknown

    init(tentativeRawValue: String) {
        self = Self(rawValue: tentativeRawValue) ?? .unknown
    }
}

extension MessageCommand: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        let commandDataUntrimmed = try [UInt8](parsing: &input, byteCount: fullLength)
        let commandData = commandDataUntrimmed.reversed().trimmingPrefix(while: { $0 == 0x00 }).reversed()
        let commandRawValue = String(decoding: commandData, as: Unicode.ASCII.self)
        self.init(tentativeRawValue: commandRawValue)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.countSize(fullLength)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        let commandData = Array(rawValue.utf8)
        out.append(contentsOf: commandData)
        let commandPaddingData = [UInt8](repeating: 0, count: fullLength - commandData.count)
        out.append(contentsOf: commandPaddingData)
    }
}

private let fullLength = 12
