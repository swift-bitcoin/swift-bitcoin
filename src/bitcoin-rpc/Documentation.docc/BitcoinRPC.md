# ``BitcoinRPC``

@Metadata {
    @DisplayName("Bitcoin RPC")
    @TitleHeading("Swift Bitcoin Module")
}

The commands of the node's JSON-RPC interface, which `bcnode` serves and `bcutil` calls.

## Overview

> Modules: [Swift Bitcoin][swiftbitcoin] | [Crypto][crypto] | [Base][base] | [Miniscript][miniscript] | [Miniscript Builder][miniscriptbuilder] | [Wallet][wallet] | [PSBT][psbt] | [Blockchain][blockchain] | [Transport][transport] | RPC | [Utility (bcutil)][bcutil] | [Node (bcnode)][bcnode]

This module is package-only: it's plumbing between `bcnode` and `bcutil`, not a library for other applications yet.
The command types, with their parameters, results and method names, live in the internal `JSONRPC` target, together
with the request and response envelopes. This module adds the server side, a `run` method on each command that
answers it from a `BlockchainService` or a `NodeService`:

```swift
let info = await GetBlockchainInfoRPC().run(blockchain: blockchain)
print(info.blocks, info.bestBlockHash)
```

`bcnode`'s `RPCService` decodes each request, routes it to its command and writes the response. `bcutil` builds
requests from its command line and prints the results.

<doc:SharedClientServerAPI> assesses what it would take to make the interface a library that other clients and
servers can share.

## Topics

### Design

- <doc:SharedClientServerAPI>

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
