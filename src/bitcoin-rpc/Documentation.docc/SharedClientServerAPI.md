# Toward a Shared Client and Server API

What it would take for other applications to call a Swift Bitcoin node, or to serve the same API, with this module.

@Metadata {
    @PageKind(article)
}

## Overview

The goal is a library that a client and a server can share. A wallet or a block explorer would use it to call a
running `bcnode`, and an application that embeds a `BlockchainService` and a `NodeService` would use it to serve
the same API over its own transport, as [Transport](/documentation/bitcointransport) lets it speak the peer-to-peer protocol over its own I/O.
`bcnode` and `bcutil` would then be two clients of that library like any other.

The module isn't there yet, so it's package-only. This article records where it stands and what the library needs.
The assessment dates from the public API review before version 1.0.

## Where it stands

Each command is a type, such as `GetBlockRPC`, with a method name, `Codable` parameters and a `Codable` result.
The types live in the internal `JSONRPC` target, which also has the request and response envelopes, `JSONRPCRequest`
and `JSONRPCResponse`. This module adds the server side: a `run(blockchain:)` or `run(node:)` method for each
command. The command types, and the small, separate server methods, are a good base for a shared API.

## What stands in the way

### Responses don't describe themselves

`JSONRPCResponse.Result` is an enum with a case for each command, but its JSON has no tag: decoding it needs the
method name, passed out of band through the decoder's `userInfo`. A client can only decode a response if it already
knows which request it answers, and has to say so through the decoder.

A typed call would remove the problem: a client sends a command and gets back that command's `Result`, decoded with
the type it already knows.

### The set of commands is closed

The parameters of a request and the result of a response are enums with a case for each of the 20 commands, and a
`switch` over method names decodes them. No one else can add a command, and adding one to the library breaks every
`switch` over the enums.

Generic envelopes, a request for a command `C` with `C.Params` and a response with `C.Result`, would let the library
grow, and let applications define their own commands.

### Request IDs must be UUIDs

[JSON-RPC 2.0][jsonrpc] allows a request ID to be a string, a number or `null`. Requests with any ID other than a
UUID string fail to decode, so most existing JSON-RPC clients can't talk to `bcnode`.

### Some requests get no answer

`stop`, `start-p2p`, `stop-p2p`, `reindex` and `reindex-stop` write no response, so the client waits until its read
timeout. JSON-RPC 2.0 requires a response to every request with an ID. A request that doesn't decode, such as one
for an unknown method, closes the connection instead of getting a `parseError` or `methodNotFound` error. Errors
other than `JSONRPCResponse.Error` aren't turned into responses either.

### The server can't be reused

The routing from a request to its command is a `switch` inside `bcnode`'s `RPCService`. An application that wants
to serve the API has to copy it. Four commands, `status`, `stop`, `start-p2p` and `connect`, aren't about the
blockchain or the node at all: `bcnode`'s `ServerApp` implements them, and `StatusRPC.Result` describes `bcnode`'s
own services.

A public handler would answer a request from a blockchain and a node. It would turn every failure into a JSON-RPC
error, and let the application register further commands, which is how `bcnode` would add its own.

### The transport isn't specified

`bcnode` speaks JSON-RPC over raw TCP: one JSON object per request and per response, each ending in `\r\n`, up to
1 MB. Most JSON-RPC clients, Bitcoin Core's included, use HTTP. A shared library has to either document the
newline framing as part of the protocol, or move to HTTP, or keep the transport out of the library, as Transport
does, and only encode and decode envelopes.

### It's not Bitcoin Core's API

The methods are Swift Bitcoin's own, such as `get-block` and `generate-to-address`. Some results borrow the names of
Bitcoin Core's fields, but they're not the same API, so tools built for Bitcoin Core can't use them. That's fine, as
long as it's a deliberate choice, and the documentation says so. The alternative is to follow Bitcoin Core's
methods and results, for compatibility with its ecosystem.

### Nothing is documented

The command types have little or no documentation, and they live in a target that isn't a product. Their results
are wire types, with hexadecimal strings and UNIX times, which suits a JSON API, but each field needs to say what it
holds and in which format.

## How to approach it

The whole effort is about the size of the Transport module's review, and most of it is design. Work from the outside in: settle what goes over the wire first, then the types that describe it, then the server
and client on top. Each step leaves `bcnode` and `bcutil` working, so the module can stay package-only until the
last one.

### 1. Decide what the API is

Two decisions shape everything else, so they come first, written down in this catalog:

- **Whose API.** Keep Swift Bitcoin's own methods, and document them as such, or follow Bitcoin Core's names,
  parameters and results, so that existing tools work. Following Bitcoin Core means positional parameters and its
  exact field names, which is more work but opens its ecosystem. Keeping its own API is simpler, and the results
  can still borrow Bitcoin Core's field names where they mean the same.
- **Which transport.** Keep the library free of transport, as Transport is: it encodes and decodes envelopes, and
  `bcnode` and `bcutil` frame them. Then document the framing `bcnode` uses, newline-separated JSON over TCP, or
  move `bcnode` to HTTP, or offer both. Either way, the library itself shouldn't depend on SwiftNIO.

### 2. Make the commands generic

Merge the `JSONRPC` target into this module, and describe a command by its types rather than by an enum case:

```swift
package protocol RPCCommand: Sendable {
    associatedtype Params: Codable & Sendable
    associatedtype Result: Codable & Sendable

    static var method: String { get }
    var params: Params { get }
}
```

Commands without parameters use an empty `Params` type that encodes as nothing, rather than `Never`. Each command
documents its method, its parameters and its result, field by field, with formats such as hexadecimal byte order and
UNIX times.

### 3. Type the envelopes

Replace the enums of parameters and results with envelopes that carry a command's types, and give requests JSON-RPC
2.0 IDs:

```swift
package enum RPCRequestID: Codable, Hashable, Sendable {
    case number(Int), string(String), null
}

package struct RPCRequest<Command: RPCCommand>: Codable, Sendable {
    package let id: RPCRequestID
    package let command: Command
}

package struct RPCResponse<Result: Codable & Sendable>: Codable, Sendable {
    package let id: RPCRequestID
    package let outcome: Swift.Result<Result, RPCError>
}
```

A client decodes a response with the type of the command it sent, so it no longer needs the method out of band. A
server first decodes only the method and ID, as an untyped header, then decodes the parameters with the type the
method names.

### 4. Add a server handler

Move the routing out of `bcnode` into a handler that maps method names to commands. It turns every failure into a
response: `parseError` for bad JSON, `methodNotFound` for an unknown method, `invalidParams`, and `internalError`
for anything else. It also answers the requests that now get no answer:

```swift
package actor RPCHandler {
    package init(blockchain: BlockchainService, node: NodeService?)

    /// Adds a command, as `bcnode` adds `stop`, `status`, `start-p2p` and `connect`.
    package func register<C: RPCCommand>(_: C.Type, run: @escaping @Sendable (C) async throws(RPCError) -> C.Result)

    /// Answers a request, or a batch of them, from its JSON.
    package func respond(to request: [UInt8]) async -> [UInt8]
}
```

The blockchain and node commands register themselves from the existing `run` methods. `bcnode`'s own commands move
to `bcnode`, registered the same way, so the library has no notion of `bcnode`'s services.

### 5. Add a client

A client is a function from a command to its result, over a transport the application provides:

```swift
package struct RPCClient: Sendable {
    package init(send: @escaping @Sendable ([UInt8]) async throws -> [UInt8])

    package func call<C: RPCCommand>(_ command: C) async throws(RPCError) -> C.Result
}
```

`bcutil` then becomes a thin layer: parse the command line into a command, call it, and print the result.

### 6. Test the two against each other

Most of the tests need no network:

- Round-trip each command's request and response through JSON.
- Run an `RPCClient` against an `RPCHandler` directly in memory, the way Transport's tests connect two nodes.
- Check the JSON-RPC 2.0 rules with fixtures: IDs of each kind, notifications, batches, and each error code.
- Keep a few end-to-end tests of `bcnode` and `bcutil` over TCP for the framing.

If the API follows Bitcoin Core, compare results with recorded Bitcoin Core responses too.

### 7. Publish

Once the API is documented and tested, make the module public and a product again, and add it back to the `Bitcoin`
umbrella. Before that, `bcnode` and `bcutil` can move to the new types one command at a time, while everything stays
package-only.

[jsonrpc]: https://www.jsonrpc.org/specification
