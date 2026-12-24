# ``BitcoinTransport``

@Metadata {
    @DisplayName("Bitcoin Transport")
    @TitleHeading("Swift Bitcoin Module")
}

The peer-to-peer protocol, also known as the _wire_ protocol: its messages, and a node that speaks it.

## Overview

> Modules: [Swift Bitcoin][swiftbitcoin] | [Crypto][crypto] | [Base][base] | [Miniscript][miniscript] | [Miniscript Builder][miniscriptbuilder] | [Wallet][wallet] | [PSBT][psbt] | [Blockchain][blockchain] | Transport | [RPC][rpc] | [Utility (bcutil)][bcutil] | [Node (bcnode)][bcnode]

Bitcoin nodes talk over TCP in messages: a 24-byte header that names the network and the message's command, and a
payload. The [protocol documentation][protocol] and the BIPs that extended it define each message; this module has a
type for each payload this implementation speaks, which conforms to ``MessagePayload``, and ``NetworkMessage`` for the
framed message.

### Craft and decode messages

Wrap a payload in a message for a network, and send its serialization:

```swift
import BitcoinTransport

let ping = PingMessage()
let message = NetworkMessage(ping, magicBytes: NodeNetwork.mainnet.magicBytes)
connection.send(message.serialized)
```

Read a message from the bytes a peer sends: its header says how long the payload is. Then decode the payload as the
type its command names:

```swift
guard let payloadSize = NetworkMessage.payloadSize(inHeader: buffer),
    payloadSize <= NetworkMessage.maxPayloadSize
else { … }
let message = try NetworkMessage(buffer.prefix(NetworkMessage.headerSize + payloadSize))
guard message.hasValidChecksum else { … }

switch message.command {
case .ping:
    let ping = try #require(try message.decodedPayload(as: PingMessage.self))
    let pong = NetworkMessage(PongMessage(answering: ping), magicBytes: message.magicBytes)
    connection.send(pong.serialized)
case .headers:
    let headers = try #require(try message.decodedPayload(as: HeadersMessage.self))
    …
default:
    break
}
```

### Run a node over your own I/O

``NodeService`` implements the protocol: the handshake, keeping connections alive, syncing headers and blocks, and
relaying transactions and blocks to and from its `BlockchainService`. It does no I/O itself, so it runs over any
transport, from SwiftNIO, as `bcnode` does, to an in-memory pair of nodes in a test. For each connection, add a peer,
pass the node the messages the peer sends, and send the peer the messages the node has for it. The node queues
its answers to a message, which you take with ``NodeService/popMessage(for:)``, and sends the messages it starts on
its own, such as block announcements, through ``NodeService/outgoingMessages(for:)``:

```swift
let node = await NodeService(blockchain: blockchain, config: .init(network: .mainnet))
let peer = await node.addPeer(host: host, port: port, incoming: false)

// Messages the node sends on its own.
Task {
    for await message in await node.outgoingMessages(for: peer) {
        connection.send(message.serialized)
    }
    connection.close()
}

// The handshake, and the answers to each message from the peer.
await node.connect(peer)
while let message = await node.popMessage(for: peer) {
    connection.send(message.serialized)
}
do {
    for try await message in connection.messages {
        try await node.processMessage(message, from: peer)
        while let answer = await node.popMessage(for: peer) {
            connection.send(answer.serialized)
        }
    }
} catch {
    connection.close()
}
await node.removePeer(peer)
```

A message that breaks the protocol makes ``NodeService/processMessage(_:from:)`` throw a ``NodeError``: disconnect
the peer. The outgoing messages end when the peer stops answering pings, which also means the connection should end.

## Topics

### Node

- ``NodeService``
- ``NodeNetwork``
- ``NodeError``
- ``PeerID``
- <doc:Design>

### Messages

- ``NetworkMessage``
- ``MessageCommand``
- ``MessagePayload``

### Handshake

- ``VersionMessage``
- ``ProtocolVersion``
- ``ProtocolServices``

### Keeping the connection

- ``PingMessage``
- ``PongMessage``
- ``FeeFilterMessage``

### Headers and inventory

- ``GetHeadersMessage``
- ``HeadersMessage``
- ``InventoryMessage``
- ``GetDataMessage``
- ``NotFoundMessage``
- ``InventoryItem``
- ``InventoryType``

### Compact blocks

- ``SendCompactMessage``
- ``CompactBlockMessage``
- ``PrefilledTransaction``
- ``GetBlockTransactionsMessage``
- ``BlockTransactionsMessage``

### Addresses

- ``AddrV2Message``
- ``NetworkAddress``
- ``IPv4Address``
- ``IPv6Address``

<!-- links -->

[swiftbitcoin]: /documentation/swiftbitcoin
[crypto]: /documentation/bitcoincrypto
[base]: /documentation/bitcoinbase
[miniscript]: /documentation/bitcoinminiscript
[miniscriptbuilder]: /documentation/bitcoinminiscriptbuilder
[wallet]: /documentation/bitcoinwallet
[psbt]: /documentation/bitcoinpsbt
[blockchain]: /documentation/bitcoinblockchain
[transport]: /documentation/bitcointransport
[rpc]: /documentation/bitcoinrpc
[bcnode]: /documentation/bitcoinnode
[bcutil]: /documentation/bitcoinutility
[protocol]: https://en.bitcoin.it/wiki/Protocol_documentation
