# WebAssembly

Build and test the Swift Bitcoin library for WebAssembly (WASI), where the node's server-only dependencies are unavailable.

## Overview

All of Swift Bitcoin's library modules — `BitcoinCrypto`, `BitcoinBase`, `BitcoinBlockchain`, `BitcoinMiniscript`, `BitcoinWallet`, `BitcoinPSBT`, `BitcoinTransport` and the `Bitcoin` umbrella — build for `wasm32-unknown-wasip1`, Swift's WebAssembly target, and their test suites run there.

The node executables `bcnode` and `bcutil node|db|chain`, and everything that depends on swift-nio, swift-lmdb, swift-otel, swift-service-lifecycle, swift-system-metrics or swift-profile-recorder, do not: those libraries have no WebAssembly support. The package gates them behind the default-enabled `Server` trait, so a WebAssembly build simply disables the default traits.

## Toolchain setup

Cross-compiling needs the open-source Swift toolchain from [swift.org](https://www.swift.org/install/) — Xcode's or swiftly's default toolchain won't do — plus the matching WebAssembly Swift SDK:

```sh
swift sdk install https://download.swift.org/swift-6.4.4-release/wasm-sdk/swift-6.4.4-RELEASE/swift-6.4.4-RELEASE_wasm.artifactbundle.tar.gz --checksum 01e9c7af493f398d545050d5279901fff0fd9f3d0bd2fb345fd5ea862063a734
```

## Building

From the package root, using the swift.org toolchain:

```sh
swift build --swift-sdk swift-6.4.4-RELEASE_wasm --disable-default-traits --disable-automatic-resolution --product Bitcoin
```

`--disable-default-traits` turns the `Server` trait off, pruning the server-only dependencies from the build. `--disable-automatic-resolution` keeps SwiftPM from pruning their pins from `Package.resolved` as a side effect. The resulting chain is in-memory only: `BlockchainService` warns and uses transient storage when a persistent data location is configured, as LMDB and NIOFileSystem have no WebAssembly support.

Without `--product`, a build also links the executables, which are `fatalError` stubs without the trait. Build a single module with `--target`, e.g. `--target BitcoinCrypto`.

## Testing

`swift test` builds every test bundle and runs it on WebAssembly through the bundled `wasmkit` runtime:

```sh
swift test --swift-sdk swift-6.4.4-RELEASE_wasm --disable-default-traits --disable-automatic-resolution
```

The `Server`-gated suites (`BitcoinNodeTests`, `BitcoinUtilityTests`, the persistence and node integration tests) are compiled out and report no tests. Everything else runs on target.

## Known limitations

Swift's WebAssembly support is young; some things don't work there yet, none of them Swift Bitcoin bugs:

- **32-bit `Int`.** On `wasm32`, `Int` is 32 bits wide. Every Bitcoin value that needs more is stored in an explicit-width type — `Amount` and `ScriptNumber` in 64 bits, `Outpoint`, `Sequence`, `Locktime`, `Block` header fields, network magic and BIP32 derivation indices in 32 unsigned bits — but their `Int`-based accessors (`Amount.satoshis`, `Sequence.rawValue`, …) trap for values that don't fit, such as the coinbase null outpoint or lock times past 2038. The library's own parsing, consensus, PSBT and script paths use the explicit-width values; only callers reading the `Int` accessors hit those traps. On every other platform, including 64-bit WebAssembly, they behave as before.
- **Recursion depth.** The WebAssembly call stack is small, so `PolicyParser` caps policy nesting at 32 levels there instead of 256 (`.tooDeep` either way), and deeply-nested async chains in `BlockchainService`'s full-block processing can exhaust it.
- **Test resources.** Foundation on WASI doesn't yet implement `Bundle` accessors, so the suites that read bundled fixture files — `BitcoinBaseTests`' Bitcoin Core script vectors, `BitcoinWalletTests`' serialized mainnet transactions — fail on resource access instead of running. The BIP39 word lists are unaffected: they're compiled into the library as Swift source, not resources.
- **Runtime quirks.** The WASI allocator and async machinery still have rough edges; a few deeply async blockchain tests trap in libc or the runtime rather than in package code.

These affect the test-runner experience more than the library: the key, script, transaction, PSBT and miniscript functionality all works on WebAssembly.
