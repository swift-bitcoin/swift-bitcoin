# TODO

Centralized tracker for actionable `TODO` comments in the source tree.

Every actionable comment carries a stable local ID in the form `// TODO-NNN: <one-line summary>`. Each ID maps to exactly one entry below, even when the same note appears at several call sites. These IDs are **not** GitHub issue numbers — when you file an issue, use the title as the issue title and paste the **What**, **Context**, and **Done when** fields into the body.

Existing GitHub issue references from the original comments are preserved in a **Related** field and in the source comment itself, so they are not lost when a local ID is assigned.

DocC tutorial placeholders (for example `// TODO: Sign the message`) are intentionally **not** tracked here: they are exercise steps in tutorial sample code, not pending work.

## Adding or resolving an item

1. Take the next unused `TODO-NNN`.
2. Rewrite the source comment as `// TODO-NNN: <one-line summary>`; use the same ID at every site for a repeated note.
3. Add an entry below with the same ID, its `path:line`, an expanded explanation, completion criteria, and any related GitHub issue number.
4. When the work lands, delete the source comment and move its entry to the **Resolved** section at the bottom of this file: keep both the index row and the full entry as a historical record. The `Where` paths in resolved entries refer to the location at the time the item was resolved.

## Index

| ID | Task | Where |
| --- | --- | --- |
| TODO-003 | Remove dead single-peer block download code | src/bitcoin-transport/NodeService.swift:1006 |
| TODO-004 | Limit block requests to peers with nothing in transit | src/bitcoin-transport/NodeService.swift:1025 |
| TODO-005 | Make handshake sends non-blocking | src/bitcoin-transport/NodeService.swift:1168, src/bitcoin-transport/NodeService.swift:1221 |
| TODO-006 | Drop explicit nil format argument | test/bitcoin-crypto/VarInt.swift:41 |
| TODO-008 | Derive signet genesis block and message header | src/bitcoin-transport/NodeNetwork.swift:10 |
| TODO-009 | Assert full P2PKH scripts in PSBT tests | test/bitcoin-psbt/BIP174Tests.swift:966, test/bitcoin-psbt/BIP174Tests.swift:1020 |
| TODO-010 | Assert full P2WPKH script in PSBT test | test/bitcoin-psbt/BIP174Tests.swift:1026 |
| TODO-011 | Assert full P2WSH script in PSBT tests | test/bitcoin-psbt/BIP174Tests.swift:1074, test/bitcoin-psbt/BIP174Tests.swift:1158 |
| TODO-012 | Assert full 2-of-2 multisig script in PSBT tests | test/bitcoin-psbt/BIP174Tests.swift:1078, test/bitcoin-psbt/BIP174Tests.swift:1162 |
| TODO-014 | Enable temp storage for sizeOnDisk assertions | test/bitcoin-rpc/CommandTests.swift:12 |
| TODO-015 | Require strictly increasing timestamps in regtest blocks | test/bitcoin-blockchain/BlockchainServiceTests.swift:47 |
| TODO-016 | Add fixed-size binary encoding protocol for size counting | src/bitcoin-transport/messages/InventoryMessage.swift:39, src/bitcoin-transport/messages/GetDataMessage.swift:40, src/bitcoin-transport/messages/NotFoundMessage.swift:40 |
| TODO-017 | Reconsider default regtest magic bytes | src/bitcoin-transport/NetworkMessage.swift:12 |
| TODO-018 | Replace self-derived block IDs with known-good vectors | test/bitcoin-blockchain/BlockTests.swift:57, test/bitcoin-blockchain/BlockTests.swift:205 |
| TODO-019 | Reuse shared block generation logic in tests | test/bitcoin-blockchain/BlockTests.swift:65 |
| TODO-020 | Use byte-array seeds in BIP39 vectors | test/bitcoin-wallet/BIP39Tests.swift:20 |
| TODO-021 | Replace hex strings with byte arrays in BIP39 vectors | test/bitcoin-wallet/BIP39Tests.swift:40 |
| TODO-022 | Confirm VarInt length prefix in taproot sighash | src/bitcoin-base/script/SignatureMessage+Taproot.swift:154 |
| TODO-023 | Move BIP341 test into wallet module to check addresses | test/bitcoin-base/BIP341Tests.swift:7 |
| TODO-024 | Restore BIP350 address assertion after module move | test/bitcoin-base/BIP341Tests.swift:478 |
| TODO-025 | Cover legacy and segwit-v0 inputs in BIP341 test | test/bitcoin-base/BIP341Tests.swift:1170 |
| TODO-026 | Add coverage for script operation parsing | src/bitcoin-base/script/Script+Operation.swift:383 |
| TODO-027 | Define scriptCode behavior for undecodable scripts | src/bitcoin-base/script/ScriptRuntime.swift:198 |
| TODO-028 | Expose public interpreter that enforces script limits | src/bitcoin-base/script/ScriptRuntime.swift:227 |
| TODO-029 | Return 0 for unparsable P2SH redeem scripts | src/bitcoin-base/script/Script.swift:327 |
| TODO-031 | Use a fixed-width type for minChainwork | src/bitcoin-blockchain/ConsensusParams.swift:143 |
| TODO-032 | Define DNS seeds for all networks | src/bitcoin-blockchain/ConsensusParams.swift:288 |
| TODO-033 | Define assumed chain size and state for all networks | src/bitcoin-blockchain/ConsensusParams.swift:306 |
| TODO-034 | Add testnet consensus parameters | src/bitcoin-blockchain/ConsensusParams.swift:389 |
| TODO-036 | Validate UInt32 height conversion on decode | src/bitcoin-blockchain/block/index/BlockRef.swift:67 |
| TODO-037 | Exercise block index ancestor tests | src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:134, src/bitcoin-blockchain/block/index/TransientBlockIndex.swift:64 |
| TODO-038 | Investigate stop block not being an ancestor of tip | src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:139, src/bitcoin-blockchain/block/index/TransientBlockIndex.swift:69 |
| TODO-039 | Make block index lookups throwing | src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:267, src/bitcoin-blockchain/block/index/TransientBlockIndex.swift:170 |
| TODO-040 | Remove redundant index equality assertion | src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:320, src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:355 |
| TODO-041 | Remove redundant search-result assertion | src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:403 |
| TODO-042 | Handle null skip during ancestor walk | src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:536, src/bitcoin-blockchain/block/index/TransientBlockIndex.swift:380 |
| TODO-043 | Model signet explicitly in address/network handling | src/bitcoin-wallet/address/Address.swift:52 |
| TODO-044 | Confirm boolean encoding matches legacy encoder | src/bitcoin-blockchain/UnspentOutput.swift:41 |
| TODO-049 | Centralize filesystem setup in service start | src/bitcoin-blockchain/BlockchainService.swift:57 |
| TODO-050 | Migrate filesystem access to NIOFileSystem | src/bitcoin-blockchain/BlockchainService.swift:68 |
| TODO-051 | Throw instead of preconditioning | src/bitcoin-blockchain/BlockchainService.swift:120 |
| TODO-052 | Replace force casts with typed throws when available | src/bitcoin-blockchain/BlockchainService.swift:193, src/bitcoin-blockchain/BlockchainService.swift:1493, src/bitcoin-blockchain/BlockchainService.swift:1736 |
| TODO-053 | Move teardown into async deinit | src/bitcoin-blockchain/BlockchainService.swift:312 |
| TODO-054 | Fix validation with multiple connections | src/bitcoin-blockchain/BlockchainService.swift:348 |
| TODO-055 | Choose best child by validation state and chainwork | src/bitcoin-blockchain/BlockchainService.swift:421 |
| TODO-056 | Traverse via block.previous for reorg robustness | src/bitcoin-blockchain/BlockchainService.swift:472 |
| TODO-057 | Let callers supply block and undo data | src/bitcoin-blockchain/BlockchainService.swift:530, src/bitcoin-blockchain/BlockchainService.swift:555 |
| TODO-058 | Throw instead of silently returning | src/bitcoin-blockchain/BlockchainService.swift:634 |
| TODO-059 | Decide whether to inspect confirmed transactions further | src/bitcoin-blockchain/BlockchainService.swift:725 |
| TODO-060 | Verify block belongs to best header chain | src/bitcoin-blockchain/BlockchainService.swift:891 |
| TODO-062 | Pass validation cache into policy checks | src/bitcoin-blockchain/BlockchainService.swift:1059 |
| TODO-063 | Batch coin index lookups | src/bitcoin-blockchain/BlockchainService.swift:1153, src/bitcoin-blockchain/BlockchainService.swift:1292 |
| TODO-065 | Avoid dummy tip lookups in sequence-lock calculation | src/bitcoin-blockchain/BlockchainService.swift:1248, src/bitcoin-blockchain/BlockchainService.swift:1387 |
| TODO-066 | Preserve original isRequested flag on held blocks | src/bitcoin-blockchain/BlockchainService.swift:1523 |
| TODO-067 | Use strict median-time-past comparison | src/bitcoin-blockchain/BlockchainService.swift:1538 |
| TODO-068 | Traverse backwards from last header | src/bitcoin-blockchain/BlockchainService.swift:1607 |
| TODO-069 | Use ancestor lookup instead of get(at:) | src/bitcoin-blockchain/BlockchainService.swift:1648 |
| TODO-070 | Track transaction count for pruning | src/bitcoin-blockchain/BlockchainService.swift:1764 |
| TODO-071 | Propagate block undo storage errors | src/bitcoin-blockchain/BlockchainService.swift:2351 |
| TODO-072 | Use UInt32.max as absent undo offset sentinel | src/bitcoin-blockchain/block/storage/BlockStorageLocator.swift:21 |
| TODO-073 | Include network magic in block undo format | src/bitcoin-blockchain/block/BlockUndo.swift:12 |
| TODO-074 | Let blockchain service choose default max file size | src/bitcoin-blockchain/block/storage/BlockStorageConfig.swift:4 |
| TODO-075 | Throw typed wallet error for malformed secret key | src/bitcoin-wallet/support/SecretKey+.swift:23 |
| TODO-080 | Use configured blocks path in storage | src/bitcoin-blockchain/block/storage/PersistentBlockStorage.swift:26 |
| TODO-081 | Prepopulate the block cache | src/bitcoin-blockchain/block/storage/PersistentBlockStorage.swift:103 |
| TODO-082 | Drop pid lock file once file locking exists | src/bitcoin-blockchain/block/storage/PersistentBlockStorage.swift:107 |
| TODO-083 | Distinguish corrupt data from file read failures | src/bitcoin-blockchain/block/storage/PersistentBlockStorage.swift:414, src/bitcoin-blockchain/block/storage/PersistentBlockStorage.swift:457 |
| TODO-084 | Document maximum undo data size | src/bitcoin-blockchain/block/storage/PersistentBlockStorage.swift:434 |
| TODO-085 | Investigate zero-length RPC decoder callbacks | src/bitcoin-node/nio/RequestDecoder.swift:13, src/bitcoin-utility/node/ResponseDecoder.swift:15 |
| TODO-086 | Add explicit stdout logging option | src/bitcoin-node/services/ServerApp.swift:97 |
| TODO-089 | Use byte arrays for signet challenge config | src/bitcoin-node/config/NodeConfig.swift:37 |
| TODO-090 | Verify public key normalization assumption | src/bitcoin-crypto/ecc/ECDSASignature.swift:357 |

## Entries

### TODO-003 — Remove dead single-peer block download code

**Where:** `src/bitcoin-transport/NodeService.swift:1006`

**What:** `processBlock` contains a commented-out block that would request the next missing blocks from the same peer when that peer has no in-transit blocks. The active implementation instead selects among peers (preferring one with no in-transit blocks and sufficient chainwork) to request missing blocks. The TODO marks the commented-out single-peer path as dead code to remove.

**Context:** The commented code documents an earlier single-peer download strategy. Leaving it in place adds noise around the current multi-peer block download logic, but there is no functional difference today because it is fully commented out.

**Done when:**
- The commented-out single-peer download block is removed, and block download behavior remains covered by the existing multi-peer logic/tests.

### TODO-004 — Limit block requests to peers with nothing in transit

**Where:** `src/bitcoin-transport/NodeService.swift:1025`

**What:** When selecting a peer to request the next missing blocks, the code already filters to peers whose `bestKnownHeader` has more chainwork than the local chain and then picks a peer with `inTransitBlocks.count == 0` (while also tracking a `lowestInTransitBlocks` threshold). The TODO suggests tightening or clarifying this selection so requests are only made to peers that have nothing in transit. The exact intended change is not fully spelled out in code.

**Context:** Block download is constrained by `config.maxInTransitBlocks` and per-peer in-transit tracking. The current condition (`inTransitBlocks < lowestInTransitBlocks, inTransitBlocks == 0`) is redundant/equivalent to "nothing in transit" under the current initialization, which makes the intended final policy ambiguous (strictly one-at-a-time per peer vs. allowing some in-flight requests).

**Related:** GitHub issues [#530](https://github.com/swift-bitcoin/swift-bitcoin/issues/530) and [#531](https://github.com/swift-bitcoin/swift-bitcoin/issues/531).

**Done when:**
- Peer selection for block requests has a clear, intentional "nothing in transit" policy (or an explicitly different policy) with no redundant condition.

### TODO-005 — Make handshake sends non-blocking

**Where:** `src/bitcoin-transport/NodeService.swift:1168`, `src/bitcoin-transport/NodeService.swift:1221`

**What:** In both the compact-block processing path (`processCompactBlock`) and the block-transactions path (`processBlockTxs`), the code awaits `blockchain.processBlock(..., immediate: true)` before continuing. The TODO labels these awaits as handshake/block-response sends that should be non-blocking. The comment is vague about which send is problematic and what "non-blocking" means in this actor context.

**Context:** `NodeService` is an actor coordinating peer messages and blockchain processing. Blocking here can delay handling of subsequent peer messages on the same path; however, changing awaits to detached/background work would affect ordering, error propagation (`invalidBlock` handling), and state updates such as `updatePeer`. The TODO does not specify the preferred concurrency structure.

**Done when:**
- The identified block-processing/send path no longer blocks peer progress in the unintended way, while preserving block validation, peer-state updates, and error behavior.

### TODO-006 — Drop explicit nil format argument

**Where:** `test/bitcoin-crypto/VarInt.swift:41`

**What:** The test parses a `VarInt` using Swift Binary Parsing with `try VarInt(parsing: &input)`. The TODO notes that an explicit `nil` format argument should be dropped. The current call already omits the argument; the TODO may be stale or may refer to an earlier/alternate overload.

**Context:** This is a small test-cleanup note around `BinaryParsing`/`BinaryCodable` API usage. There is no production behavior impact.

**Done when:**
- The test uses the intended `VarInt(parsing:)` overload with no redundant format argument, and the stale TODO is removed if no change is needed.

### TODO-008 — Derive signet genesis block and message header

**Where:** `src/bitcoin-transport/NodeNetwork.swift:10`

**What:** `NodeNetwork.magicBytes` returns `params.magicBytes` for all networks, but the TODO notes that signet's genesis block and message header/magic bytes still need to be derived/confirmed for the signet case (especially custom signet via `signet(challenge:)`). The implementation currently does not special-case signet.

**Context:** Signet (BIP325) uses different network parameters than testnet/regtest and custom signets can be defined by a challenge script. The correct magic bytes/genesis association for the project's signet support needs to be verified against BIP325 and the intended default/custom signet behavior.

**Done when:**
- Signet network parameters (including magic bytes and genesis block/header association) are correctly derived/defined for supported signet configurations.

### TODO-009 — Assert full P2PKH scripts in PSBT tests

**Where:** `test/bitcoin-psbt/BIP174Tests.swift:966`, `test/bitcoin-psbt/BIP174Tests.swift:1020`

**What:** The BIP174 PSBT tests currently assert P2PKH prevout scripts only by opcode count (`ops.count == 5`). The TODO requests asserting the full expected script structure/content instead. This would make the tests more specific about the expected P2PKH script.

**Context:** A canonical P2PKH script is `OP_DUP OP_HASH160 PUSH(20-byte hash) OP_EQUALVERIFY OP_CHECKSIG`. Counting ops is a weak check and can miss incorrect script bytes/opcode details.

**Done when:**
- The affected PSBT tests assert the full expected P2PKH scripts (or an equivalent exact script match) rather than only opcode count.

### TODO-010 — Assert full P2WPKH script in PSBT test

**Where:** `test/bitcoin-psbt/BIP174Tests.swift:1026`

**What:** The PSBT test for a P2SH-P2WPKH input currently checks only `redeemScript.isSegwit`. The TODO requests asserting the full expected P2WPKH redeem script. This is a test-strengthening change.

**Context:** For P2SH-P2WPKH, the redeem script is a witness program `OP_0 PUSH(20-byte key hash)`. The current `isSegwit` check is weaker than verifying the exact witness version and program.

**Done when:**
- The test asserts the full expected P2WPKH redeem script/witness program contents.

### TODO-011 — Assert full P2WSH script in PSBT tests

**Where:** `test/bitcoin-psbt/BIP174Tests.swift:1074`, `test/bitcoin-psbt/BIP174Tests.swift:1158`

**What:** Two PSBT tests verify segwit script form with `redeemScript.isSegwit` or `witnessPrevout.script.isSegwit` but do not assert the full expected P2WSH script. The TODO requests full script assertions for these P2WSH cases.

**Context:** P2WSH scripts are witness programs of the form `OP_0 PUSH(32-byte script hash)`. As with TODO-010, checking only `isSegwit` does not confirm the exact script hash/program.

**Done when:**
- The affected tests assert the full expected P2WSH script contents.

### TODO-012 — Assert full 2-of-2 multisig script in PSBT tests

**Where:** `test/bitcoin-psbt/BIP174Tests.swift:1078`, `test/bitcoin-psbt/BIP174Tests.swift:1162`

**What:** The P2WSH multisig PSBT tests partially assert the witness script by checking `OP_2`, `OP_2`, and `OP_CHECKMULTISIG` at specific positions. The TODO requests asserting the full 2-of-2 multisig witness script, including the pushed pubkeys and overall script structure.

**Context:** These tests already inspect key derivation paths for the expected pubkeys, but the witness script assertion itself is incomplete. A full script assertion would directly tie the expected keys to the script being tested.

**Done when:**
- Both tests assert the complete expected 2-of-2 multisig witness script (all ops/keys in order).

### TODO-014 — Enable temp storage for sizeOnDisk assertions

**Where:** `test/bitcoin-rpc/CommandTests.swift:12`

**What:** The `getblockchaininfo` RPC test constructs a `BlockchainService` with `.swiftTesting` and asserts `output1.sizeOnDisk == 0` (with a commented note `// 293`). The TODO indicates temporary storage should be enabled so `sizeOnDisk` can be asserted meaningfully. The test currently expects zero.

**Context:** `sizeOnDisk` depends on persisted blockchain data. With the current in-memory/testing setup it is zero, which makes the assertion weak and environment-independent. Enabling temp storage would require a test setup/teardown strategy and a stable expected value or a more robust assertion.

**Done when:**
- The test uses a temporary on-disk blockchain storage configuration and asserts `sizeOnDisk` in a stable, intentional way.

### TODO-015 — Require strictly increasing timestamps in regtest blocks

**Where:** `test/bitcoin-blockchain/BlockchainServiceTests.swift:47`

**What:** The traffic-limit blockchain sync test generates multiple regtest blocks in sequence (`generateTo`) after a TODO noting regtest blocks should require strictly increasing timestamps. The test currently relies on default block generation behavior and does not assert timestamp monotonicity.

**Context:** Bitcoin block timestamps must satisfy consensus/median-time-past rules; regtest policies may be looser in some implementations. The TODO is brief and does not specify whether the requirement belongs in block generation, validation, or only this test setup.

**Done when:**
- Regtest block generation/validation enforces the intended strictly increasing timestamp rule (or the test is adjusted to construct such timestamps explicitly), and the affected test reflects that rule.

### TODO-016 — Add fixed-size binary encoding protocol for size counting

**Where:** `src/bitcoin-transport/messages/InventoryMessage.swift:39`, `src/bitcoin-transport/messages/GetDataMessage.swift:40`, `src/bitcoin-transport/messages/NotFoundMessage.swift:40`

**What:** Inventory-carrying P2P messages compute encoded byte size by writing a `VarInt` count and then looping over items to `counter.count(item)`. The TODO suggests introducing a fixed-size binary encoding/size-counting protocol so fixed-size item sequences can be counted without per-item dynamic counting overhead or boilerplate.

**Context:** `InventoryItem` is a fixed-size P2P structure; its count contribution could be derived from a static size. The code uses the local `BinaryCodable`/`BinarySizeCounter` APIs from `BitcoinCrypto` and Swift Binary Parsing. The TODO is an internal API/design improvement; it should not change wire encoding.

**Done when:**
- A fixed-size encoding/size-counting abstraction exists and these message size-counting paths use it (or an equivalent simplification) without changing serialized output.

### TODO-017 — Reconsider default regtest magic bytes

**Where:** `src/bitcoin-transport/NetworkMessage.swift:12`

**What:** `NetworkMessage` defaults its `magicBytes` argument to `NodeNetwork.regtest.magicBytes`. The TODO questions whether regtest should be the default network magic for message construction. Changing this would affect call sites that rely on the default.

**Context:** Network magic bytes identify the P2P network (mainnet/testnet/regtest/signet) and are part of message framing. A regtest default is convenient for local tests but risky if production/mainnet code accidentally omits an explicit network.

**Done when:**
- The default magic-bytes behavior is deliberately chosen (e.g., require explicit magic/network, or document/keep regtest) and call sites are updated accordingly.

### TODO-018 — Replace self-derived block IDs with known-good vectors

**Where:** `test/bitcoin-blockchain/BlockTests.swift:57`, `test/bitcoin-blockchain/BlockTests.swift:205`

**What:** `BlockTests` computes or relies on values derived in-test (including a short transaction ID derived from the genesis block and comments around expected short txid values) rather than using independently known-good vectors. The TODO asks to replace these self-derived IDs with known-good expected values.

**Context:** Using self-derived expectations can make tests circular: they confirm the implementation matches itself rather than an external reference. This is especially relevant for block/transaction identifiers and BIP152 short txid calculations.

**Done when:**
- The affected tests compare against vetted external/known-good vectors (or clearly documented fixtures) instead of values derived by the code under test.

### TODO-019 — Reuse shared block generation logic in tests

**Where:** `test/bitcoin-blockchain/BlockTests.swift:65`

**What:** The "Block 1" test manually constructs a coinbase transaction, merkle root, witness commitment, and block header/tx list, with comments showing how values were obtained via CLI steps. The TODO indicates this setup should reuse shared block generation logic instead of duplicating block-construction details in the test.

**Context:** The test is a regression/vector-style check for a specific regtest block. Refactoring to shared generation helpers can reduce duplication but must preserve the exact block/tx bytes and hash expectations that make the test meaningful.

**Done when:**
- The test uses shared block-generation/setup helpers where practical while keeping the same expected block/coinbase vector assertions.

### TODO-020 — Use byte-array seeds in BIP39 vectors

**Where:** `test/bitcoin-wallet/BIP39Tests.swift:20`

**What:** The BIP39 test converts the derived seed to a hex string (`toSeed(...).hex`) and compares against the expected hex string from the vector, then converts back to bytes for `ExtendedKey`. The TODO requests using byte-array seeds directly in the vectors/comparison.

**Context:** This is a test-data/style cleanup. The BIP39 vectors currently store hex strings (`expectedSeed`/`expectedXPriv` etc.), so switching to byte arrays also implies changing how vectors are represented or decoded.

**Done when:**
- BIP39 test vectors provide seed bytes directly (or are compared as bytes) without an unnecessary hex-string round trip.

### TODO-021 — Replace hex strings with byte arrays in BIP39 vectors

**Where:** `test/bitcoin-wallet/BIP39Tests.swift:40`

**What:** The BIP39 test vectors are declared as `[String: [[String]]]` with entropy, mnemonic, seed, and xpriv represented as strings (mostly hex). The TODO requests replacing hex strings with byte arrays in the vector data. This overlaps with TODO-020 but is broader (all hex fields, not just seed).

**Context:** The vectors are sourced/generated in a hex-string form today, which is readable but requires repeated hex decoding in tests. Changing representation touches the large embedded vector table and the test decoding logic.

**Done when:**
- The embedded BIP39 vectors use byte-array literals/data for binary fields and the tests consume them without per-field hex parsing.

### TODO-022 — Confirm VarInt length prefix in taproot sighash

**Where:** `src/bitcoin-base/script/SignatureMessage+Taproot.swift:154`

**What:** When building the BIP341/taproot signature message and an annex is present, the code hashes only `annex` bytes (`SHA256` of `annex.span.bytes`) but includes a TODO questioning whether the compact-size/VarInt length prefix (`compact_size(size of annex) || annex`) should be included as specified. The code comment above the TODO states that the hash should be of the prefixed annex.

**Context:** BIP341 defines `sha_annex` as `SHA256(compact_size(size of annex) || annex)`, where `annex` includes the `0x50` prefix. If the length prefix is omitted, signatures involving annexes would be computed incorrectly. Existing tests/vectors that cover annex spending would be needed to confirm behavior (the comment alone indicates uncertainty).

**Done when:**
- The annex hash matches BIP341's `sha_annex` definition (including compact-size prefix) and is covered by a test/vector that exercises annex-present sighash computation.

### TODO-023 — Move BIP341 test into wallet module to check addresses

**Where:** `test/bitcoin-base/BIP341Tests.swift:7`

**What:** The BIP341 test suite lives in `bitcoin-base` tests but includes a TODO noting it should move into the wallet module so it can also check addresses. Currently the tests validate taproot script pubkeys/tweaks/control blocks and other BIP341 vectors, but not address encoding.

**Context:** BIP341 test vectors include BIP350 (bech32m) address expectations; address encoding/decoding may belong in the wallet module's API surface. Moving tests across modules affects test target dependencies and may require making the right helpers public/internal for testability.

**Related:** GitHub issue [#220](https://github.com/swift-bitcoin/swift-bitcoin/issues/220).

**Done when:**
- The relevant BIP341/BIP350 address assertions run from the wallet test module (or an equivalent location with wallet address APIs available), without losing existing BIP341 coverage.

### TODO-024 — Restore BIP350 address assertion after module move

**Where:** `test/bitcoin-base/BIP341Tests.swift:478`

**What:** In the BIP341 wallet-style vector test, the test computes `scriptPubKey` and compares leaf hashes, merkle root, tweak, tweaked pubkey, and control blocks, but it does not assert the expected BIP350 bech32m address even though `expectedBIP350Address` is present in the test data. The TODO marks this assertion as temporarily omitted pending the module move (see TODO-023).

**Context:** The commented omission is tied to module placement: address encoding is not asserted in the current base test. Once address APIs are available in the target test module, the expected BIP350 address should be checked against the derived script/tweaked output.

**Done when:**
- The test asserts `expectedBIP350Address` for each applicable vector case and the TODO is removed.

### TODO-025 — Cover legacy and segwit-v0 inputs in BIP341 test

**Where:** `test/bitcoin-base/BIP341Tests.swift:1170`

**What:** The BIP341 taproot test builds and verifies a transaction spending a taproot input but leaves a second, partially constructed transaction (with commented-out `expectedSignedTx`) unused. The TODO notes that the test should also cover legacy and segwit-v0 inputs in the BIP341 context, which would exercise sighash/verification behavior across mixed input types.

**Context:** BIP341 defines taproot key-path and script-path spending and specifies signature hash rules that interact with other input types in the same transaction. Bitcoin Core's BIP341 test vectors include cases mixing input versions; covering them here would strengthen confidence that `Transaction` verification/signing matches consensus expectations.

**Done when:**
- The test includes a case (or cases) that spends a legacy and/or segwit-v0 input alongside taproot inputs as relevant to BIP341 vectors.
- The expected sighash/witness/verification assertions pass for those inputs.

### TODO-026 — Add coverage for script operation parsing

**Where:** `src/bitcoin-base/script/Script+Operation.swift:383`

**What:** `Script.Operation.encodeMinimally(_:)` has a special case for 1-byte pushes that maps `0x81` to `OP_1NEGATE` and values `1...16` to `OP_n`, otherwise emitting a push-bytes op. The TODO sits inside this branch, indicating the minimal-encoding/parsing path lacks direct test coverage (especially around edge values like negative one, 0x81, and the 1..16 boundary).

**Context:** Bitcoin Script has canonical/minimal number encodings and dedicated opcodes for small integers; incorrect minimal encoding can change script bytes and affect hashing, script comparison, or interoperability with Core.

**Done when:**
- Unit tests cover `encodeMinimally`/operation parsing for 1-byte cases including `-1` (`0x81`), `1...16`, and a non-minimal/single-byte value that should remain a push.
- Behavior is confirmed against expected Script/Bitcoin Core semantics.

### TODO-027 — Define scriptCode behavior for undecodable scripts

**Where:** `src/bitcoin-base/script/ScriptRuntime.swift:198`

**What:** `getScriptCode(sigs:)` walks the raw script bytes by parsing operations to build a filtered `scriptCode` (FindAndDelete behavior for legacy signatures). If an operation fails to parse, the code currently hits `preconditionFailure()` with a TODO asking what the correct behavior should be for undecodable scripts.

**Context:** Legacy `OP_CHECKSIG`/`CHECKMULTISIG` scriptCode construction must match Bitcoin Core's consensus behavior, including how malformed/undecodable script bytes are treated during signature hashing. Using a precondition makes malformed-script handling crashy and may diverge from consensus.

**Done when:**
- The undecodable-op case is handled with consensus-compatible behavior (or an explicit, documented error path that matches Core).
- Tests cover a legacy signature-hash case involving undecodable script data.

### TODO-028 — Expose public interpreter that enforces script limits

**Where:** `src/bitcoin-base/script/ScriptRuntime.swift:227`

**What:** `ScriptRuntime.execute(_:)` is private and performs step-by-step opcode execution. The TODO indicates there should be a public interpreter entry point that runs a script while enforcing script limits (size/element/opcount/sigop-budget related constraints as applicable) rather than only exposing lower-level execution.

**Context:** Script evaluation in Bitcoin is subject to consensus and policy limits; callers need a safe, canonical way to execute scripts without bypassing those checks. A public, limit-enforcing API would also clarify the intended surface for base script evaluation.

**Done when:**
- A public interpreter API exists that executes scripts and enforces the relevant limits.
- Existing/added tests demonstrate limit enforcement through that public entry point.

### TODO-029 — Return 0 for unparsable P2SH redeem scripts

**Where:** `src/bitcoin-base/script/Script.swift:327`

**What:** `Script.sigopCount(inputScript:)` returns the accurate sigop count for non-P2SH scripts, or for P2SH extracts the redeem script from the last push of `scriptSig` and returns its sigop count. If the redeem script cannot be extracted/parsed, the code hits `fatalError()` with a TODO questioning the expected semantics.

**Context:** P2SH (BIP16) sigop counting depends on the redeem script pushed in scriptSig; malformed cases must be handled in a way compatible with Bitcoin Core (which treats unparsable redeem scripts as having 0 sigops for the P2SH-specific counting path, rather than crashing).

**Done when:**
- The unparsable/missing-redeem-script case is handled per Bitcoin Core semantics (no crash).
- Tests cover P2SH sigop counting with malformed or non-script last pushes.

### TODO-031 — Use a fixed-width type for minChainwork

**Where:** `src/bitcoin-blockchain/ConsensusParams.swift:143`

**What:** `ConsensusParams.minChainwork` is stored as `Chainwork` (a byte array-like value) with a commented note suggesting a fixed-width type. The TODO asks to replace this with a fixed-width representation.

**Context:** `minChainwork` is a 256-bit consensus parameter (32 bytes) used for assume-valid/minimum-chain-work checks during sync. A fixed-width type would make size/endianness expectations explicit and reduce the risk of malformed lengths.

**Done when:**
- `minChainwork` uses a fixed-width 256-bit (or equivalent fixed-size) type.
- Construction/comparison sites compile and preserve existing consensus values.

### TODO-032 — Define DNS seeds for all networks

**Where:** `src/bitcoin-blockchain/ConsensusParams.swift:288`

**What:** In the non-regtest signet consensus configuration, DNS seed/fixed seed setup is commented out and marked TODO. Other networks/branches also lack fully defined seed data.

**Context:** DNS seeds and fixed peer seeds are used for peer discovery; missing definitions mean signet (and potentially other networks) cannot bootstrap peers the same way as Bitcoin Core without manual configuration.

**Done when:**
- DNS seeds (and fixed seeds where appropriate) are defined for each supported network, including signet.
- Network configuration exposes them in a form usable by the node/peer-discovery code.

### TODO-033 — Define assumed chain size and state for all networks

**Where:** `src/bitcoin-blockchain/ConsensusParams.swift:306`

**What:** The signet branch leaves `assumed_blockchain_size` / `assumed_chain_state_size` commented out and marked TODO. These estimates are not defined across all supported networks.

**Context:** Bitcoin Core exposes assumed blockchain/chainstate sizes for UI/validation and resource expectation purposes. While not consensus-critical, missing values make network metadata incomplete and inconsistent across networks.

**Done when:**
- Assumed blockchain and chainstate sizes are defined for all supported networks.
- Values are wired into `ConsensusParams`/chain metadata consistently.

### TODO-034 — Add testnet consensus parameters

**Where:** `src/bitcoin-blockchain/ConsensusParams.swift:389`

**What:** The consensus-params file defines parameters for some networks (including regtest and signet options) but has a TODO indicating testnet consensus parameters are missing.

**Context:** Testnet (including modern testnet variants as supported by this project) requires its own genesis/activation heights/checkpoints/magic/assume-valid and related parameters to validate blocks and interoperate with the network.

**Done when:**
- Testnet consensus parameters are added and selectable.
- Basic chain identification/validation paths work against known testnet values.

### TODO-036 — Validate UInt32 height conversion on decode

**Where:** `src/bitcoin-blockchain/block/index/BlockRef.swift:67`

**What:** `BlockRef` decodes `height` by reading a little-endian `UInt32` and converting it with `Int(UInt32(...))`. The TODO flags that this conversion/validation should be made explicit on decode.

**Context:** `BlockRef` persists/indexes block heights; while heights are expected to fit in signed integer ranges used by the codebase, decode should defensively validate the range/representation rather than relying on an unchecked assumption.

**Done when:**
- Height decoding validates the `UInt32` value before/when converting to `Int` and rejects invalid values.
- A decode test covers an out-of-range/invalid encoded height case.

### TODO-037 — Exercise block index ancestor tests

**Where:** `src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:134`, `src/bitcoin-blockchain/block/index/TransientBlockIndex.swift:64`

**What:** Both persistent and transient block indexes contain `missingBlocks(tip:stop:max:exclude:)` logic with a commented-out cap (`min(max, tip.height - stop.height)`) and a TODO noting ancestor-related tests need to be exercised.

**Context:** `missingBlocks` is used to find header/block data to download or process along an ancestor path. Off-by-one or ancestor-selection mistakes can cause unnecessary work or missed blocks; the same logic exists in two index implementations.

**Done when:**
- Tests exercise `missingBlocks`/ancestor traversal behavior for both index implementations (or shared logic).
- The commented cap/behavior is either validated and enabled or removed with rationale.

### TODO-038 — Investigate stop block not being an ancestor of tip

**Where:** `src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:139`, `src/bitcoin-blockchain/block/index/TransientBlockIndex.swift:69`

**What:** `missingBlocks` walks backward while `current.height > stop.height` (with an equality-by-id check commented out) and carries a TODO questioning cases where the stop block is not an ancestor of the tip. As written, the function assumes the stop is on the same active/ancestral line.

**Context:** Block indexes can contain forks/stale blocks; ancestor-walk utilities must define expected behavior when `stop` is not an ancestor. The current assumption can lead to incorrect traversal or infinite/invalid lookups if misused.

**Done when:**
- The expected precondition/behavior for non-ancestor `stop` is defined and enforced.
- Tests cover ancestor and non-ancestor stop cases (returning expected result or error).

### TODO-039 — Make block index lookups throwing

**Where:** `src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:267`, `src/bitcoin-blockchain/block/index/TransientBlockIndex.swift:170`

**What:** `get(_ id: BlockHash) -> BlockRef?` returns an optional in both index implementations. The TODO suggests making lookups throwing instead.

**Context:** Some callers may require a present block ref and currently must unwrap or branch; a throwing API can distinguish "not found" (or storage errors, in persistent index contexts) from successful lookup and make failure handling explicit. Changing this affects both index implementations and their call sites.

**Done when:**
- Lookup APIs are converted to a throwing form (or an equivalent explicit error API) consistently for persistent and transient indexes.
- Call sites and tests are updated to handle the new error behavior.

### TODO-040 — Remove redundant index equality assertion

**Where:** `src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:320`, `src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:355`

**What:** In `undo(from:backTo:)` and `reactivate(from:backTo:)`, the persistent index computes an in-memory `refs` result, performs the persistent mutation to get `refs2`, then asserts `refs == refs2`. The TODO marks these equality assertions as redundant.

**Context:** These assertions double-check that the in-memory and LMDB-backed traversal/mutation paths produce identical results. They are useful for debugging but may be unnecessarily expensive or noisy in normal operation; removing them should only happen if confidence is backed by tests.

**Done when:**
- The redundant assertions are removed or replaced with a justified check.
- Tests cover undo/reactivate behavior for persistent index consistency.

### TODO-041 — Remove redundant search-result assertion

**Where:** `src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:403`

**What:** `undoLastBlock()` computes the new best result from in-memory cache (`result`) and from persistent storage (`result2`) then asserts equality before returning. The TODO marks this assertion as redundant.

**Context:** Like TODO-040, this is a defensive consistency check between in-memory and persistent index state during chain undo. It can mask the real source of divergence with an assert instead of a structured error, and may be unnecessary once behavior is well tested.

**Done when:**
- The redundant assertion is removed or replaced with an intentional consistency check.
- Undo-last-block behavior is covered by tests for both in-memory and persistent paths.

### TODO-042 — Handle null skip during ancestor walk

**Where:** `src/bitcoin-blockchain/block/index/PersistentBlockIndex.swift:536`, `src/bitcoin-blockchain/block/index/TransientBlockIndex.swift:380`

**What:** The shared ancestor-walk logic (`_lastCommonAncestor`) asserts both refs have non-nil `skip` pointers and then force-unwraps `skip` while jumping back. The TODO notes null skip during ancestor walk is not handled.

**Context:** Skip pointers accelerate ancestor/locator traversal but may be absent or malformed depending on index construction/state; force-unwrapping can trap. The logic should either guarantee skip pointers exist by construction or handle a missing skip safely.

**Done when:**
- Ancestor walking no longer relies on unchecked force-unwraps for missing `skip` pointers.
- Tests cover ancestor lookup across heights where skip pointers may be absent or at boundaries.

### TODO-043 — Model signet explicitly in address/network handling

**Where:** `src/bitcoin-wallet/address/Address.swift:52`

**What:** `Address.isCompatibleWithChain(_:)` maps wallet networks to chain identifiers, treating segwit testnet addresses as compatible with `testnet`/`testnet4` and any other non-mainnet/testnet chain as regtest-compatible. The TODO notes signet should be modeled explicitly.

**Context:** Signet is a distinct Bitcoin network with its own chain identifier but shares some address characteristics with testnet-style networks. The current fallback can misclassify signet/regtest/custom chains.

**Done when:**
- Address/network compatibility handling has an explicit signet representation/case.
- Tests confirm signet addresses/chains are accepted only where intended and regtest behavior remains correct.

### TODO-044 — Confirm boolean encoding matches legacy encoder

**Where:** `src/bitcoin-blockchain/UnspentOutput.swift:41`

**What:** `UnspentOutput.encode(into:)` writes `isCoinbase` as a `UInt8` (`1` or `0`) before the output and height. The TODO asks to confirm this boolean encoding matches the legacy encoder/expected on-disk or wire format.

**Context:** `UnspentOutput` is binary-coded (used for persisted UTXO/coin data); changing boolean encoding would break decoding compatibility with existing serialized data. The comment also notes the field is saved first to allow a null marker (`UInt8.max`) in optional decoding.

**Done when:**
- Boolean encoding is verified against the legacy/expected format and documented in code/tests.
- Round-trip (and, if applicable, legacy fixture) tests confirm compatibility.

### TODO-049 — Centralize filesystem setup in service start

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:57`

**What:** During `init`, when `config.dataLocation` is `.defaultPath`, the service computes the data directory (`~/.swift-bitcoin/data`) inline. The TODO marks this as setup logic that should be centralized in the service start/initialization path rather than embedded in the `init` body.
**Context:** `BlockchainService` currently mixes directory resolution, filesystem creation, index/storage construction, and genesis seeding in `init`. Consolidating filesystem setup would make startup behavior easier to reason about and align with other lifecycle work (e.g. storage/index initialization) that already depends on the resolved data location.
**Done when:**
- Default/custom data-directory resolution and any required filesystem preparation are handled by a single, clearly defined startup/setup path.
- `init` no longer contains ad-hoc default-path filesystem setup logic.

### TODO-050 — Migrate filesystem access to NIOFileSystem

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:68`

**What:** `init` uses `Foundation.FileManager` to create the data directory (`createDirectory(atPath:withIntermediateDirectories:)`). The pending work is to replace this Foundation-based access with `_NIOFileSystem.FileSystem` APIs, consistent with other file operations in the service.
**Context:** The codebase already imports and uses `_NIOFileSystem` (e.g. `FileSystem.shared.removeItem` during reindex). Mixing `FileManager` and NIOFileSystem splits error handling and concurrency style for the same storage area.
**Done when:**
- Data-directory creation uses `_NIOFileSystem` (no `FileManager` for this path).
- Failure handling preserves the existing `InitError.dataDirIssue` behavior.

### TODO-051 — Throw instead of preconditioning

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:120`

**What:** When seeding a fresh chain, genesis block storage and index insertion use `try!` (`blockStorage.storeGenesisBlock(...)` and `blockIndex.addGenesisBlock(...)`). The TODO asks to surface these failures as thrown initialization errors instead of crashing.
**Context:** Genesis seeding happens during service startup; I/O or index corruption can make these operations fail. A thrown `InitError` (or a dedicated error) lets callers handle a bad data directory or storage failure gracefully, unlike a precondition/fatal error.
**Done when:**
- Genesis storage/index failures are propagated as thrown errors from `init`.
- No `try!` remains in the genesis-seeding path.

### TODO-052 — Replace force casts with typed throws when available

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:193`, `src/bitcoin-blockchain/BlockchainService.swift:1493`, `src/bitcoin-blockchain/BlockchainService.swift:1736`

**What:** `validationTask` is typed as `Task<(), any Swift.Error>?` and several sites rethrow caught errors with `throw error as! Error` (the module's `Error` type). The TODO notes this should be replaced with typed throws once Swift/task typing makes it possible to preserve the concrete error type.
**Context:** The force cast assumes only `BlockchainService.Error` can escape those tasks/paths; if a different error ever appears, it will trap. This is a Swift typing limitation around untyped/erased task failure today, not a domain-rule decision.

```swift
private var validationTask: Task<(), Error>? = nil // desired, once typed throws allow
// ...
} catch {
    throw error // no force cast
}
```

**Done when:**
- Validation/task error paths no longer use `error as! Error`.
- The thrown error type is preserved statically (typed throws) or otherwise handled without a trapping cast.

### TODO-053 — Move teardown into async deinit

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:312`

**What:** `shutdown()` currently performs async teardown (cancel/wait for reindex and validation tasks, flush block storage, finish/unsubscribe channels) because `deinit` is intentionally empty. The TODO defers this cleanup to `deinit async` once the language/runtime support is available and adopted.
**Context:** `BlockchainService` is an actor owning background tasks and storage resources. Manual `shutdown()` is easy to forget; async deinitialization would make resource cleanup automatic while still allowing task cancellation and flushes to be awaited.
**Done when:**
- Teardown logic runs from `deinit async` (or equivalent language-supported async destruction).
- `shutdown()` is removed or reduced to a compatibility wrapper, with no leaked tasks/subscriptions on deinit.

### TODO-054 — Fix validation with multiple connections

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:348`

**What:** `nextBlockToValidate()` selects the next merkle-validated block to connect. When multiple candidate children exist at the next height, it currently picks the ancestor of `bestHeader` and preconditions it descends from `activeTip`. The TODO indicates this logic is not correct/complete when there are multiple connections (forks/peers supplying competing branches).
**Context:** During header-first sync or reorgs, several blocks can share the same parent height. The validator must choose a block that actually extends the active tip and is on the path toward the best-work header; mishandling multiple candidates can stall validation or trap on the precondition.
**Done when:**
- `nextBlockToValidate()` correctly handles multiple children at `activeTip.height + 1` across fork/reorg scenarios.
- No precondition failure occurs solely because multiple valid/competing connections exist.

### TODO-055 — Choose best child by validation state and chainwork

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:421`

**What:** `blockInfo(for:)` computes the `next` block by taking `blockIndex.get(at: ref.height + 1)` (a single block at that height). The TODO notes it should instead choose the best child considering validation state and chainwork.
**Context:** There can be multiple blocks at the same height on different forks. Returning an arbitrary height-indexed block can report the wrong `next` hash; the meaningful "next" is the child on the most-work/active (or best validated) branch, similar to how chain selection works.
**Done when:**
- `blockInfo(for:)` selects `next` from the block's children using validation status and chainwork (preferring the active/best branch).
- Forked blocks at the same height do not cause an arbitrary `next` value.

### TODO-056 — Traverse via block.previous for reorg robustness

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:472`

**What:** `headers(matching:)` finds the first locator hit by scanning heights and then returns headers by ascending height from `heightFrom` to `heightTo` using `blockIndex.get(at:)`. The TODO asks to traverse via `block.previous` links instead.
**Context:** Height-based lookup assumes a single linear chain at each height, which is fragile across forks/reorgs. Walking the `previous` chain from a known header is robust to competing branches and matches how locator-based header sync is typically reasoned about (Bitcoin Core walks by ancestor links).
**Done when:**
- Header responses are built by following `previous` references from the located header/tip path, not by height-only indexing.
- Behavior remains correct when forks exist at the same heights.

### TODO-057 — Let callers supply block and undo data

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:530`, `src/bitcoin-blockchain/BlockchainService.swift:555`

**What:** Both `undoCoins(_:)` and `redoCoins(_:)` load the block (and undo data, for undo) from `blockStorage` using the ref's locator. The TODO suggests allowing callers to pass the already-available block/undo data.
**Context:** Callers performing reorgs or block connection may already have the block/undo in memory; re-reading from storage adds I/O and couples these helpers to storage availability. Supplying data also makes the operations easier to test and reuse.
**Done when:**
- `undoCoins`/`redoCoins` can operate on caller-provided block/undo data (with storage lookup as an optional convenience).
- Reorg/validation paths avoid redundant storage reads where data is already present.

### TODO-058 — Throw instead of silently returning

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:634`

**What:** In `reindex(decodeOnly:headersOnly:)`, failure to remove the coin index directory is currently handled by a commented-out `return` and then a `fatalError`. The TODO (left on the commented `return`) indicates this path should throw a proper error instead of silently returning.
**Context:** Reindexing is a user-triggered operation; filesystem issues (permissions, missing paths) should be reported to the caller. Silent return would leave reindex in an undefined partial state, while `fatalError` crashes the process.
**Done when:**
- Coin/block index directory removal failures during reindex throw a descriptive error.
- The commented-out silent `return` and the `fatalError` are removed from this path.

### TODO-059 — Decide whether to inspect confirmed transactions further

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:725`

**What:** `missingTransactions(matching:)` removes IDs found in the mempool and currently stops there; a commented block shows an earlier approach that also scanned stored blocks for confirmed transactions. The TODO asks for a decision on whether confirmed (on-chain) transactions should be inspected here.
**Context:** This method is used to answer inventory/getdata-style queries for missing transactions. Scanning all stored blocks is expensive, but ignoring confirmed transactions may cause redundant requests or miss the intended semantics depending on caller expectations (mempool-only vs. any-known-tx).
**Done when:**
- The intended semantics (mempool-only or mempool+confirmed) are documented and implemented.
- The commented-out block scan is either replaced with an efficient confirmed-tx check or removed with rationale.

### TODO-060 — Verify block belongs to best header chain

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:891`

**What:** In `nextMissingBlocks(upTo:activeChainTip:lastCommonBlock:exclude:)`, blocks with status `.merkle` or `.active` are treated as already available and advance `lastCommonBlock` without confirming they lie on the best header chain. The TODO flags that this membership should be verified.
**Context:** This function builds a download list toward `bestHeader`. In the presence of forks, an active/merkle block may exist but not be an ancestor on the selected best-header path; incorrectly advancing `lastCommonBlock` can skew the download window or skip needed blocks.
**Done when:**
- The code verifies candidate blocks are on the intended best-header/active ancestry before treating them as common.
- Download selection behaves correctly when known blocks exist on stale forks.

### TODO-062 — Pass validation cache into policy checks

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:1059`

**What:** During `addTransaction(_:)`, script verification is performed with `.standard` and then `.mandatory` configs, but there is no validation cache passed/shared. The TODO notes the policy checks should receive a validation cache.
**Context:** Script verification is expensive. Bitcoin Core uses validation caches to avoid re-verifying scripts already known valid; policy vs consensus checks can share results safely when keyed appropriately. Without a cache, mempool admission does redundant work.
**Done when:**
- Standard/mandatory script verification paths use a validation cache (or equivalent shared cache).
- Cache usage does not change consensus/policy correctness for script validity.

### TODO-063 — Batch coin index lookups

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:1153`, `src/bitcoin-blockchain/BlockchainService.swift:1292`

**What:** Both mempool prechecks and `calculatePrevHeights(_:)` fetch each input coin with individual `coinIndex.get(...)` calls inside loops. The TODO asks to batch these lookups.
**Context:** Coin/index backends (especially persistent ones) can benefit from batched reads, reducing per-item overhead and actor hop/IO costs for transactions with many inputs. The two sites perform the same kind of per-input coin resolution.
**Done when:**
- Input coin retrieval supports a batched/indexed lookup path used by mempool checks and prev-height calculation.
- Behavior for missing/spent/mempool-excluded coins remains unchanged.

### TODO-065 — Avoid dummy tip lookups in sequence-lock calculation

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:1248`, `src/bitcoin-blockchain/BlockchainService.swift:1387`

**What:** Sequence-lock evaluation for mempool acceptance builds a dummy "next tip" `BlockRef` (with a synthetic header/time/chainwork) to represent the block being evaluated, then passes it into `calculateSequenceLocks` / `evaluateSequenceLocks`. The TODO asks to avoid these dummy tip lookups/placeholders.
**Context:** The real need is the next block height and the current tip's median-time-past context; constructing fake `BlockRef` values is brittle and requires preconditions to tolerate invalid refs. A clearer API would accept explicit height/time/ancestor context.

```swift
// Current placeholder used for "next block" context:
let nextTip = BlockRef(
    .init(previous: tip.header.id, merkleRoot: .zero, time: Date(timeIntervalSince1970: 0), target: 0),
    height: tip.height + 1, chainwork: .zero, chainTxCount: 0)
```

**Done when:**
- Sequence-lock helpers take explicit context (height / previous tip / MTP) without synthesizing dummy `BlockRef`s.
- BIP68 lock-time/height checks for mempool admission keep the same semantics.

### TODO-066 — Preserve original isRequested flag on held blocks

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:1523`

**What:** When processing a newly connected header, `processHeader` drains held blocks that descend from it and calls `acceptBlock` with `isRequested: false`. The TODO notes the original `isRequested` flag (stored when the block was first held) should be preserved.
**Context:** `acceptBlock` uses `isRequested` as an anti-DoS gate for unrequested blocks (skipping some cases unless they have sufficient work/are near tip). Held blocks may have originally been requested; dropping that fact can cause legitimate blocks to be skipped or handled under stricter unrequested rules.
**Done when:**
- Held block entries retain their original `isRequested` value.
- Replay/acceptance after header connection passes the preserved flag to `acceptBlock`.

### TODO-067 — Use strict median-time-past comparison

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:1538`

**What:** Header timestamp validation currently accepts a header when `header.time >= medianTimePast(for: previousHeader)`. The TODO asks to use a strict median-time-past comparison.
**Context:** Bitcoin's MTP rule requires a block's timestamp to be strictly greater than the median time of the previous 11 blocks (BIP113 context). Using `>=` would accept a header equal to MTP, which is looser than consensus expects.

```swift
guard await header.time > medianTimePast(for: previousHeader) else {
    throw .headerTooOld
}
```

**Done when:**
- Header validation rejects timestamps that are equal to median time past.
- The comparison matches the intended BIP113/Bitcoin Core MTP rule.

### TODO-068 — Traverse backwards from last header

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:1607`

**What:** In `getNextWorkRequired`, the testnet/non-retargeting branch walks backwards by loading `blockIndex.get(at: height)` while searching for the last non-special-min-difficulty block. The TODO (and nearby comment showing Bitcoin Core's `pindex->pprev` loop) asks to traverse backward via header/parent links instead of height lookup.
**Context:** Height-based access is less robust on forked chains than following `previous`/ancestor links from the supplied `lastHeader`. The function already receives `lastHeader`, so walking its ancestry avoids accidental dependence on a canonical height index.
**Done when:**
- The min-difficulty/testnet backwalk follows `previous`/ancestor references from `lastHeader`.
- The returned target is unchanged for the same chain history.

### TODO-069 — Use ancestor lookup instead of get(at:)

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:1648`

**What:** In `calculateNextWorkRequired`, the `preventBlockStorms` branch selects the base block with `blockIndex.get(at: heightFirst)`. The TODO asks to use an ancestor lookup from `lastHeader` instead (as in Bitcoin Core's `GetAncestor`).
**Context:** As with other height lookups, `get(at:)` is ambiguous when multiple forks exist at a height. Ancestor lookup from `lastHeader` guarantees the base is on the same chain as the header being evaluated.
**Done when:**
- The base block is resolved via an ancestor lookup from `lastHeader`.
- Difficulty retargeting uses the correct first block of the same difficulty period on forked histories.

### TODO-070 — Track transaction count for pruning

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:1764`

**What:** When `acceptBlock` skips an unrequested pruned block, it detects pruning by `block.txs.count != 0` but has a TODO to track transaction count for pruning. The current heuristic is noted as a previously-processed/pruned block case.
**Context:** Pruning decisions need reliable metadata about whether block data/transactions are present. Counting transactions ad hoc or inferring from an empty `txs` array can be ambiguous; explicit transaction-count tracking (as Bitcoin Core does with chain tx counts/block data status) would make prune/skip logic clearer.
**Done when:**
- Block/index metadata tracks transaction counts (or an equivalent persisted signal) needed for pruning logic.
- The unrequested/pruned-block skip path uses that metadata instead of the current ambiguous check.

### TODO-071 — Propagate block undo storage errors

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:2351`

**What:** After connecting a block, the undo data is stored with `try! await blockStorage.store(blockUndo, forBlockAt: blockOnlyLocator)`. The TODO asks to propagate storage errors instead of crashing.
**Context:** Undo data is required to disconnect blocks during reorgs. A disk/write failure here is an operational error; trapping with `try!` can crash the node after the block was otherwise processed. Propagating the error allows the caller/validation path to handle persistence failure safely.
**Done when:**
- Undo-data storage failures are thrown/handled as errors, not `try!`.
- Failure handling leaves block/index state consistent (no silent loss of required undo data).

### TODO-072 — Use UInt32.max as absent undo offset sentinel

**Where:** `src/bitcoin-blockchain/block/storage/BlockStorageLocator.swift:21`

**What:** `BlockStorageLocator.hasUndoOffset` currently treats `undoOffset != -1` as present, while the binary encoding already uses `UInt32.max` to represent absent `file`/`offset`/`undoOffset` values (decoded as `-1`). The TODO asks to use `UInt32.max` as the sentinel consistently.
**Context:** The locator is serialized as three `UInt32` values where `UInt32.max` means "none". Internally it uses `-1` for convenience, but the presence check's comment/intent indicates the sentinel should be expressed in terms of the on-disk `UInt32.max` convention to avoid mixed conventions.
**Done when:**
- Absent undo offset is represented/checked consistently with the `UInt32.max` on-disk sentinel.
- Encoding/decoding and `hasUndoOffset`/placeholder semantics agree on the same sentinel convention.

### TODO-073 — Include network magic in block undo format

**Where:** `src/bitcoin-blockchain/block/BlockUndo.swift:12`

**What:** `BlockUndo` serialization currently writes only a 4-byte length prefix followed by the spent-coin payload, and the decoder reads the same layout. The commented-out code shows the intended format should also include the network magic at the start and validate it on decode.

**Context:** Block undo data is persisted alongside block files and must be read back by the same node configuration. Including a magic value would make undo files self-identifying and reduce the chance of silently parsing undo data from the wrong network or a misaligned/corrupted file.

**Done when:**
- `BlockUndo` encoding/decoding includes the network magic in the format.
- Decoding rejects data whose magic does not match the expected network.

### TODO-074 — Let blockchain service choose default max file size

**Where:** `src/bitcoin-blockchain/block/storage/BlockStorageConfig.swift:4`

**What:** `BlockStorageConfig` hardcodes a default `maxFileSize` of `0x8000000` (128 MiB) in its initializer. The TODO indicates this default should be selected by the blockchain service (or higher-level policy) rather than fixed in storage config.

**Context:** Block file rollover policy affects disk layout and compatibility with expected Bitcoin Core-style blk/rev file behavior. Different networks, modes, or service-level settings may need different defaults, so the storage layer should not own the policy decision.

**Done when:**
- The default max block-file size is supplied by the blockchain service/configuration path.
- `BlockStorageConfig` no longer embeds the policy default as an unexplained hardcoded constant.

### TODO-075 — Throw typed wallet error for malformed secret key

**Where:** `src/bitcoin-wallet/support/SecretKey+.swift:23`

**What:** `SecretKey.init?(wif:metadata:)` currently returns `nil` for malformed WIF input, with commented-out throws for invalid version byte and invalid secret-key encoding. The pending work is to replace these silent failures with a typed wallet error so callers can distinguish failure reasons.

**Context:** WIF parsing can fail for multiple reasons (Base58 decode failure, wrong version byte, bad payload length, or bad compression flag). Throwing a specific error improves wallet/RPC diagnostics and avoids collapsing distinct input problems into `nil`.

**Done when:**
- WIF parsing reports failure via a typed wallet error (or an equivalent typed throwing API).
- Call sites are updated to handle the specific malformed-input cases.

### TODO-080 — Use configured blocks path in storage

**Where:** `src/bitcoin-blockchain/block/storage/PersistentBlockStorage.swift:26`

**What:** `PersistentBlockStorage` always derives `blocksDir` as `path.appending(config.blocksSubdirectoryName)`, ignoring the possibility that `BlockStorageConfig.path`/configuration should directly control the blocks directory location. The TODO marks that configured path handling needs to be used correctly.

**Context:** Node data layout is user/configuration-facing. Storage currently logs and creates a `blocks` subdirectory under the provided path; if configuration semantics differ (e.g. path already points at the blocks directory), this can create the wrong directory structure or split data across locations.

**Done when:**
- Block storage resolves its on-disk directory using the intended `BlockStorageConfig` path contract.
- Startup/create/open behavior is consistent with configured data location settings.

### TODO-081 — Prepopulate the block cache

**Where:** `src/bitcoin-blockchain/block/storage/PersistentBlockStorage.swift:103`

**What:** After scanning block/undo files and initializing file-size state, storage initialization ends without loading any blocks into `blockCache`. The TODO indicates the cache should be prepopulated.

**Context:** `PersistentBlockStorage` keeps an in-memory `OrderedDictionary` cache for blocks and undo data, but currently only fills it lazily on retrieval/store. Prepopulation could improve startup or initial sync behavior; the exact warm-up set is not specified by the TODO.

**Done when:**
- Storage initialization preloads the intended block cache entries (policy-defined by implementer).
- Cache warm-up does not change block/undo lookup correctness.

### TODO-082 — Drop pid lock file once file locking exists

**Where:** `src/bitcoin-blockchain/block/storage/PersistentBlockStorage.swift:107`

**What:** `PersistentBlockStorage.deinit` contains only a TODO about dropping a pid lock file once file locking exists. There is no actual lock-file management in this type today.

**Context:** A pid/lock file is a common way to prevent multiple processes from using the same data directory concurrently. The TODO is vague about where the lock file is created; the intent is likely to replace or clean up pid-lock handling when real file locking is implemented.

**Done when:**
- Data-directory locking uses an actual file-locking mechanism.
- Any obsolete pid lock-file lifecycle behavior is removed or cleaned up as appropriate.

### TODO-083 — Distinguish corrupt data from file read failures

**Where:** `src/bitcoin-blockchain/block/storage/PersistentBlockStorage.swift:414`, `src/bitcoin-blockchain/block/storage/PersistentBlockStorage.swift:457`

**What:** Both block and undo reads catch any filesystem/read error and report `BlockStorageError.corruptedBlockData`. The same error is also used for decode failures, so I/O problems (missing permissions, short reads, transient filesystem errors) are indistinguishable from malformed on-disk data.

**Context:** Storage callers may need different recovery or reporting behavior for corrupt block files versus operational file-access failures. Collapsing these cases also makes logs misleading, because the code logs "issue reading the file..." but throws a corruption error.

**Done when:**
- File-system/read failures map to a dedicated storage error.
- Decode/format validation failures continue to map to a corruption-specific error.

### TODO-084 — Document maximum undo data size

**Where:** `src/bitcoin-blockchain/block/storage/PersistentBlockStorage.swift:434`

**What:** `retrieveUndo(_:)` computes `maxBlockSize` as `config.maxBlock + MemoryLayout<UInt32>.size` and uses it as the buffered read capacity, but the rationale/limit for undo records is not documented. The TODO asks for documentation of the maximum undo data size.

**Context:** Undo records contain spent-coin data for a block and are read using a bounded buffer. Unlike blocks, their maximum encoded size is not obvious from this code; documenting the bound (or deriving it from a justified formula) is needed to avoid accidental truncation or overly permissive reads.

**Done when:**
- The code documents the expected maximum undo-record size and why the chosen bound is safe.
- The read limit is adjusted if the documented bound differs from the current `maxBlock`-based assumption.

### TODO-085 — Investigate zero-length RPC decoder callbacks

**Where:** `src/bitcoin-node/nio/RequestDecoder.swift:13`, `src/bitcoin-utility/node/ResponseDecoder.swift:15`

**What:** Both RPC byte-to-message decoders return `.needMoreData` when `buffer.readableBytes > 0` is false. The TODO questions why the decoder is being invoked with zero readable bytes.

**Context:** In SwiftNIO decoder pipelines, zero-length decode calls can happen in specific channel/buffer states; the correct behavior depends on expected framing and EOF semantics. Without confirmation, the current guard may be harmless, but the reason for these callbacks should be understood to avoid hiding framing bugs.

**Done when:**
- The zero-readable-bytes case is explained (by code comments or design) or eliminated if unnecessary.
- Decoder behavior for empty buffers/EOF is covered by tests appropriate to the RPC framing used.

### TODO-086 — Add explicit stdout logging option

**Where:** `src/bitcoin-node/services/ServerApp.swift:97`

**What:** `ServerApp` currently computes `logToStdout` as `config.logging != nil || config.logging == nil`, which is always true. As a result, stdout logging is effectively always enabled regardless of OTel logging configuration, and there is no explicit config switch.

**Context:** Node logging can be routed to OpenTelemetry and/or stdout. The current condition makes the intended policy unclear and prevents operators from choosing "OTel only" or another explicit mode through configuration.

**Done when:**
- Node configuration exposes an explicit stdout-logging option or an unambiguous logging-mode rule.
- `ServerApp` uses that option to decide whether to include the stdout log handler.

### TODO-089 — Use byte arrays for signet challenge config

**Where:** `src/bitcoin-node/config/NodeConfig.swift:37`

**What:** `NodeConfig.signetChallenge` is stored as an optional hex `String` and encoded as a string. The TODO indicates the challenge should be represented as a byte array instead.

**Context:** Signet challenge data is script/bytes-oriented (typically parsed from hex for consensus/signing configuration). A byte-array representation would avoid repeated hex parsing/validation at use sites and make invalid hex handling an explicit config boundary concern.

**Done when:**
- Signet challenge configuration uses a byte-array type in the config model.
- Config parsing/encoding and any signet startup paths are updated to the new representation.

### TODO-090 — Verify public key normalization assumption

**Where:** `src/bitcoin-crypto/ecc/ECDSASignature.swift:357`

**What:** `verifyECDSA(sigData:hash:pubkey:)` parses and normalizes the ECDSA signature, but the TODO questions whether an assumption about public-key normalization/format is being relied on. There is also a commented-out empty-pubkey guard.

**Context:** libsecp256k1 verification expects a parsed public key object; this code parses `pubkey.data` via `ecPubkeyParse` before verifying. The exact assumption to verify (e.g., whether compressed/uncompressed normalization or non-empty input is guaranteed by callers) is not spelled out in code.

**Done when:**
- The public-key format/normalization assumption is confirmed and documented in code.
- Any required guard or normalization step is implemented (or the stale TODO/comment is removed with justification).

## Resolved

Completed items, kept for history instead of being deleted. The `Where` paths refer to the location at the time the item was resolved.

### Resolved index

| ID | Task | Where |
| --- | --- | --- |
| TODO-002 | Set fee filter to max money during IBD, reset afterward | src/bitcoin-transport/NodeService.swift:766 |
| TODO-007 | Apply peer fee filter when relaying inventory | src/bitcoin-transport/PeerState.swift:78 |
| TODO-013 | Allow fee filter rate to be set via RPC | src/bitcoin-transport/NodeState.swift:10 |
| TODO-030 | Support arbitrary numbers of tapscript leaves | src/bitcoin-base/script/TapscriptTree.swift:14 |
| TODO-035 | Reject invalid public keys in witness data during verification | src/bitcoin-base/transaction/Transaction+verify.swift:255 |
| TODO-045 | Restrict ModU wrapper to tapscript | src/bitcoin-miniscript-builder/dsl/Wrapper.swift:114 |
| TODO-046 | Resolve conflicting miniscript protocol conformances | src/bitcoin-miniscript-builder/dsl/Fragment.swift:221, src/bitcoin-miniscript-builder/dsl/Fragment.swift:249, src/bitcoin-miniscript-builder/dsl/Fragment.swift:252, src/bitcoin-miniscript-builder/dsl/Fragment.swift:275, src/bitcoin-miniscript-builder/dsl/Fragment.swift:278, src/bitcoin-miniscript-builder/dsl/Fragment.swift:345, src/bitcoin-miniscript-builder/dsl/Fragment.swift:423 |
| TODO-047 | Replace variadic overloads with parameter packs | src/bitcoin-miniscript-builder/dsl/Fragment.swift:428 |
| TODO-048 | Add ModO conformance for tapscript fragments | src/bitcoin-miniscript-builder/dsl/Fragment.swift:456 |
| TODO-061 | Sync minimum fee rate with node state | src/bitcoin-blockchain/BlockchainService.swift:1010 |
| TODO-064 | Handle fees reported by input validation | src/bitcoin-blockchain/BlockchainService.swift:1169 |
| TODO-076 | Reject empty miniscript argument lists | src/bitcoin-miniscript/parsing/ASTNode.swift:43, src/bitcoin-miniscript/parsing/ASTNode.swift:46 |
| TODO-077 | Reject undersized miniscript argument lists | src/bitcoin-miniscript/parsing/ASTNode.swift:49 |
| TODO-078 | Parameterize tapscript mode in the AST | src/bitcoin-miniscript/parsing/ASTNode.swift:158 |
| TODO-079 | Use x-only key data for tapscript keys | src/bitcoin-miniscript/parsing/ASTNode.swift:453 |
| TODO-087 | Avoid shutting down on peer connection timeouts | src/bitcoin-node/services/ServerApp.swift:404, src/bitcoin-node/services/AutoConnectService.swift:67 |
| TODO-088 | Throw coder errors instead of fatalError | src/bitcoin-node/nio/MessageCoder.swift:32, src/bitcoin-node/nio/MessageCoder.swift:36 |
| TODO-091 | Extract signatures from signed PSBTs | src/bitcoin-psbt/PartiallySignedTx.swift:510 |
| TODO-092 | Fail PSBT signer checks instead of preconditioning | src/bitcoin-psbt/PartiallySignedTx.swift:771 |
| TODO-093 | Validate pubkeys in Hash160 preimages | src/bitcoin-psbt/PartiallySignedTx.swift:821 |
| TODO-094 | Remove test-only PSBT ordering | src/bitcoin-psbt/PartiallySignedTx.swift:856, src/bitcoin-psbt/PartiallySignedTx.swift:873 |
| TODO-095 | Narrow VarInt bound for transport messages | src/bitcoin-crypto/codec/Binary/VarInt.swift:11 |

### Resolved entries

#### TODO-002 — Set fee filter to max money during IBD, reset afterward

**Where:** `src/bitcoin-transport/NodeService.swift:766`

**What:** After a peer handshake completes, `NodeService` unconditionally sends a BIP133 `feefilter` message using `state.feeFilterRate`. The TODO suggests that while initial block download (IBD) is in progress the node should advertise a "max money" fee filter (effectively suppressing fee-filter-based relay expectations) and then reset the filter to the normal rate once IBD finishes. The current code has no IBD-conditional behavior.

**Context:** BIP133 defines `feefilter` so peers can avoid relaying transactions below a node's minimum fee rate. During IBD a node is focused on block sync and may not want to apply/advertise its normal mempool fee policy the same way; the comment's intent is consistent with that, but the code does not reference a concrete BIP133/Bitcoin Core rule. Any "max money" value and the IBD/reset trigger need to be chosen to match the project's blockchain/IBD state.

**Done when:**
- During IBD the node sends a fee filter representing the chosen "max money" rate, and after IBD completes it sends/uses the configured normal `feeFilterRate`.

**Resolution:** As Bitcoin Core's `MaybeSendFeefilter`, `NodeService` advertises the maximum fee rate (`Amount.maxMoney` sat/kvB) while its blockchain is in initial block download, since it doesn't want transactions yet, and its minimum relay fee rate afterwards. It records the rate last sent to each peer (`PeerState.sentFeeFilterRate`, Core's `m_fee_filter_sent`) and, when a new active block finds it out of initial block download, queues a `feefilter` for each peer whose rate changed. Core's periodic resend and `FeeFilterRounder` aren't adopted: with no dynamic mempool minimum, the rate only changes on leaving initial block download.

#### TODO-007 — Apply peer fee filter when relaying inventory

**Where:** `src/bitcoin-transport/PeerState.swift:78`

**What:** `PeerState` stores a per-peer `feeFilterRate` (BIP133) but the value is not applied when relaying inventory. The TODO indicates that transaction inventory relay should respect the peer's fee filter rate. The codebase location for the actual relay filtering is not identified by this comment.

**Context:** BIP133 allows a peer to advertise the minimum feerate it wants for relayed transactions. Applying it requires comparing a transaction's feerate to `feeFilterRate` before announcing/inv-relaying it to that peer, while avoiding filtering of non-tx inventory as appropriate.

**Related:** GitHub issue [#188](https://github.com/swift-bitcoin/swift-bitcoin/issues/188).

**Done when:**
- Transaction inventory relay consults the peer's `feeFilterRate` and skips tx announcements below that rate; non-transaction inventory behavior is unchanged.

**Resolution:** `NodeService` announces a new mempool transaction only to peers it passes: its fee, from the new `BlockchainService.mempoolEntry(for:)`, must be at least the peer's `feeFilterRate` for its policy virtual size (`PeerState.passesFeeFilter(fee:virtualSize:)`), as Bitcoin Core's `SendMessages`. A transaction that has left the mempool before it's announced isn't announced. Block inventory is unchanged.

#### TODO-013 — Allow fee filter rate to be set via RPC

**Where:** `src/bitcoin-transport/NodeState.swift:10`

**What:** `NodeState.feeFilterRate` is stored as mutable node state (defaulting to 1 sat/vbyte) and is used when sending BIP133 `feefilter` messages. The TODO indicates this rate should be configurable through RPC, but there is no RPC surface referenced here.

**Context:** BIP133 exposes a node's minimum fee filter for transaction relay. Exposing this via RPC would require defining/implementing the command, validating units/range, updating node state, and likely advertising the updated filter to peers.

**Related:** GitHub issue [#189](https://github.com/swift-bitcoin/swift-bitcoin/issues/189).

**Done when:**
- An RPC can read/update the node's fee filter rate with appropriate validation, and node state/peer notifications use the updated value.

**Resolution:** Superseded by following Bitcoin Core, which has no fee filter setting: it advertises the higher of its mempool's minimum fee rate and its minimum relay fee rate (`-minrelaytxfee`), a startup option. `NodeState.feeFilterRate` is removed, and `NodeService` advertises `NodeParams.minRelayFeeRate`, which defaults to Core's 100 sat/kvB and comes from the node's `minRelayFeeRate` configuration option. The old rate was 1 sat/kvB, documented as 1 sat/vB, and `NodeParams.feeFilterRate` and the `feeRate` option were never read. A minimum fee rate of the mempool's own, raised as it fills, would be a separate item.

#### TODO-030 — Support arbitrary numbers of tapscript leaves

**Where:** `src/bitcoin-base/script/TapscriptTree.swift:14`

**What:** `TapscriptTree.init(_:leafVersion:)` currently preconditions that the scripts array is non-empty and has at most 8 elements, then manually builds a tree for counts 1 through 8. The TODO calls for supporting arbitrary numbers of tapscript leaves.

**Context:** BIP341 taproot script trees are Merkle trees over script leaves and do not impose an 8-leaf limit; limiting to 8 prevents representing valid taproot trees. Any generalization must preserve the current tree shape/ordering semantics where they are relied upon (or define a clear construction rule).

**Done when:**
- `TapscriptTree` can be constructed from any non-empty leaf count (> 8 included).
- Tests verify merkle root/tweak behavior for larger trees and existing cases remain unchanged.

**Resolution:** Commit ea43cc0 ("Rework TapscriptTree around scripts and leaves") replaced the version-and-bytes representation with a `Hashable`, `Sendable` tree of `Leaf` values (`Script` plus leaf version, `0xc0` by default), with `init?(_: [Script])` and `init?(_: [Leaf])` building balanced trees from any non-empty collection. `balanced(_:)` puts the largest power of two of the leaves less than their count in the left branch and recurses, so the first leaves are deepest and the leaf order is preserved. `TaprootAddress.init(_:scripts:network:)` dropped its `scripts.count <= 8` and `internalKey.hasEvenY` preconditions and passes the scripts straight to `TapscriptTree(scripts)`; `leaves`, `merkleRoot`, and `controlBlock(forLeafAt:internalKey:)` replaced `calcMerkleRoot()`, `leafs`, and `getOutputKey(secretKey:)`, and branch hashes now compare bytes rather than hex strings. `MalformedInputTests.tapscriptTreeLeaves(count:)` covers 1, 2, 3, 8, 9, and 17 leaves, checking leaf order, control blocks, and that every leaf spends; `taprootOddY` covers odd-Y internal keys. The `script-to-address` help text now describes the leaves as being given in order rather than in breadth-first order.

#### TODO-035 — Reject invalid public keys in witness data during verification

**Where:** `src/bitcoin-base/transaction/Transaction+verify.swift:255`

**What:** During taproot (BIP341) script-path verification, the code derives `outputKey` from witness control-block data using `PublicKey(xOnly:hasEvenY:)!` and force-unwraps the result. The TODO indicates invalid public keys in witness data should be rejected gracefully.

**Context:** Witness data is untrusted input; malformed x-only/public-key encodings must cause script/transaction verification failure, not a runtime trap. This is a consensus-safety/robustness issue.

**Done when:**
- Invalid witness-derived public keys are detected and produce a verification/script error.
- A test covers a taproot spend with invalid witness key data that fails without crashing.

#### TODO-045 — Restrict ModU wrapper to tapscript

**Where:** `src/bitcoin-miniscript-builder/dsl/Wrapper.swift:114`

**What:** The `D_` miniscript wrapper (`d:` / `DUP IF [X] ENDIF`) is currently declared as conforming to `ModU` unconditionally. The TODO states `ModU` should be restricted to tapscript contexts.

**Context:** Miniscript correctness properties depend on script context (legacy P2WSH vs tapscript); some wrappers/fragments have different type/modifier validity under tapscript rules. Over-broad `ModU` conformance can allow DSL compositions that are invalid for the intended script version.

**Done when:**
- `ModU` conformance for the `d:` wrapper is restricted to the correct tapscript-only condition/type.
- DSL/type-level or unit tests demonstrate invalid non-tapscript compositions are rejected.

#### TODO-046 — Resolve conflicting miniscript protocol conformances

**Where:** `src/bitcoin-miniscript-builder/dsl/Fragment.swift:221`, `src/bitcoin-miniscript-builder/dsl/Fragment.swift:249`, `src/bitcoin-miniscript-builder/dsl/Fragment.swift:252`, `src/bitcoin-miniscript-builder/dsl/Fragment.swift:275`, `src/bitcoin-miniscript-builder/dsl/Fragment.swift:278`, `src/bitcoin-miniscript-builder/dsl/Fragment.swift:345`, `src/bitcoin-miniscript-builder/dsl/Fragment.swift:423`

**What:** Several miniscript fragment types (`AndOr`, `AndV`, `AndB`, `AndN`/related commented sites, and `OrI`) contain commented-out conditional conformances (notably `ModO`/`ModN`/`ModD` variants) marked as conflicting. The DSL currently keeps only a subset of conformances enabled to avoid Swift protocol-conformance conflicts.

**Context:** Miniscript's type/modifier system allows multiple valid property combinations depending on child fragment properties. Swift cannot express overlapping conditional conformances for the same protocol, so the current workaround can make valid miniscript expressions inexpressible in the DSL.

**Done when:**
- The conflicting-conformance design is resolved (e.g., via type restructuring/newtype wrappers) so the intended modifier combinations are representable.
- Tests cover miniscript compositions that were previously blocked by the commented-out conformances.

```swift
// Example of the current conflict pattern (simplified):
extension AndOr: ModO where X: ModZ, Y: ModO, Z: ModO {}
// TODO-046: Resolve conflicting miniscript protocol conformances
// extension AndOr: ModO where X: ModO, Y: ModZ, Z: ModZ { }
```

#### TODO-047 — Replace variadic overloads with parameter packs

**Where:** `src/bitcoin-miniscript-builder/dsl/Fragment.swift:428`

**What:** `Thresh` is implemented as a fixed-arity generic struct (`Thresh<X0, X1, X2, X3>`) taking exactly four child expressions plus `k`, with a TODO to replace variadic overloads/arity-specific types with Swift parameter packs.

**Context:** Miniscript `thresh(k, X1, ..., Xn)` is naturally variadic. Fixed-arity generics force duplication and limit expressible policies; parameter packs would allow one generic definition over a variable number of child fragments while preserving type-level constraints.

**Done when:**
- `Thresh` (and related API surface) uses parameter packs/variadic generics instead of fixed-arity overloads.
- Existing thresh constructions still compile and new arities are supported by the same type.

```swift
// Sketch of intended direction:
public struct Thresh<each X: ExpB /* + W constraints as needed */>: ExpB {
    public init(_ k: Int, _ children: repeat each X) { /* ... */ }
}
```

#### TODO-048 — Add ModO conformance for tapscript fragments

**Where:** `src/bitcoin-miniscript-builder/dsl/Fragment.swift:456`

**What:** `Thresh` currently has `ModZ` conditional conformance when all children are `ModZ`, but no `ModO` conformance. The TODO indicates `ModO` conformance should be added for tapscript fragments.

**Context:** In miniscript, `o` (one-arg satisfaction) and related modifiers affect which compositions are valid in tapscript-specific policies. Missing `ModO` conformance can prevent valid tapscript miniscript expressions using `thresh` from type-checking in the DSL.

**Done when:**
- `Thresh` gains the correct `ModO` conformance(s) for tapscript-compatible child combinations.
- Type-level/tests cover a tapscript miniscript expression that requires `Thresh: ModO`.

```swift
// Sketch (actual constraints depend on miniscript rules):
extension Thresh: ModO /* where appropriate child modifiers hold */ {}
```

#### TODO-061 — Sync minimum fee rate with node state

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:1010`

**What:** `checkFeeRate()` is a stub that always returns `true`. The TODO indicates it should be synchronized with node/state-configured minimum fee rate settings rather than unconditionally accepting.
**Context:** Bitcoin Core enforces dynamic and configured minimum relay/fee-rate policies; without syncing to node state, mempool acceptance cannot honor operator-configured fee filtering. The current stub makes fee-rate policy ineffective.
**Done when:**
- `checkFeeRate()` consults the relevant node/mempool fee-rate configuration or state.
- Transactions below the configured minimum fee rate are rejected according to policy.

**Resolution:** `BlockchainService.Config.minRelayFeeRate` (Bitcoin Core's `-minrelaytxfee`, default 100 sat/kvB) replaces the stub: mempool prechecks reject a transaction with `TransactionValidationError.feeTooLow` when its fee is below that rate for its policy virtual size, which counts each sigop as 20 vB as Core's `GetVirtualTransactionSize` does. The rate moved from `NodeParams` to the blockchain's configuration, as Core keeps it in its mempool options, and `NodeService` advertises it in `feefilter`. The mempool has no dynamic minimum of its own yet, since it isn't size-limited.

#### TODO-064 — Handle fees reported by input validation

**Where:** `src/bitcoin-blockchain/BlockchainService.swift:1169`

**What:** Mempool prechecks call `tx.checkInputs(...)` and discard its result (`_ = try await ...`). The TODO indicates the fee value reported by input validation should be handled.
**Context:** `checkInputs` (like Bitcoin Core's `CheckTxInputs`) computes/validates fee-related information. The fee is needed for mempool policy decisions such as fee rate, minimum relay fee, and later prioritization/eviction; ignoring it loses that signal.
**Done when:**
- The fee (or fee-related result) from `checkInputs` is captured and used by mempool acceptance/policy logic.
- Fee-dependent policy checks no longer rely on placeholders.

**Resolution:** Mempool prechecks keep the fee `checkInputs` returns and use it for the minimum relay fee check (TODO-061). The fee and policy virtual size of each mempool transaction are kept as a `MempoolEntry`, read with `BlockchainService.mempoolEntry(for:)`, for fee-dependent relay.

#### TODO-076 — Reject empty miniscript argument lists

**Where:** `src/bitcoin-miniscript/parsing/ASTNode.swift:43`, `src/bitcoin-miniscript/parsing/ASTNode.swift:46`

**What:** During miniscript desugaring, `pk` and `pkh` fragments index `args[0]` directly. The TODO marks that empty argument lists should be rejected explicitly instead of trapping or indexing out of bounds.

**Context:** Miniscript parsing/desugaring should fail with a parse error for malformed expressions. `pk` and `pkh` require a key argument; malformed input must be reported deterministically, especially for untrusted descriptor/miniscript strings.

**Done when:**
- `pk` and `pkh` desugaring validates argument count before access.
- Empty/missing-argument cases produce a defined parse/validation error rather than a runtime crash.

#### TODO-077 — Reject undersized miniscript argument lists

**Where:** `src/bitcoin-miniscript/parsing/ASTNode.swift:49`

**What:** The `and_n` desugaring branch assumes two arguments (`args[0]` and `args[1]`) without validating the list size. The code should reject undersized argument lists explicitly.

**Context:** `and_n(X,Y)` is a two-argument miniscript fragment. As with other malformed miniscript input, argument-count validation should surface a normal parse/typing failure instead of an out-of-bounds trap.

**Done when:**
- `and_n` checks that at least two arguments are present before desugaring.
- Undersized argument lists return a clear parse/validation error.

#### TODO-078 — Parameterize tapscript mode in the AST

**Where:** `src/bitcoin-miniscript/parsing/ASTNode.swift:158`

**What:** In wrapper-property computation for `d:` (`d` wrapper), the code contains commented logic for adding the `u` modifier when in tapscript mode (`if tapscript { mods.append(.u) }`). The AST/property logic currently has no tapscript-mode parameter to make this decision.

**Context:** Miniscript type/modifier rules differ slightly between legacy/script contexts and tapscript. Hardcoding or omitting tapscript-specific behavior can make property analysis incorrect for tapscript miniscript.

**Done when:**
- The AST/property evaluation path carries an explicit tapscript-mode flag or equivalent context.
- The `d:` wrapper applies tapscript-specific modifier rules based on that context, with tests covering both modes.

#### TODO-079 — Use x-only key data for tapscript keys

**Where:** `src/bitcoin-miniscript/parsing/ASTNode.swift:453`

**What:** When compiling `pk_h` to script operations, the code hashes `key.compressedData!` and emits a legacy-style `DUP HASH160 <hash> EQUALVERIFY` construction. The TODO indicates tapscript key handling should use x-only key data instead.

**Context:** Tapscript/miniscript-in-tapscript uses x-only public keys (32-byte) rather than compressed SEC1 pubkeys (33-byte). Using compressed-key hashing in a tapscript path would produce the wrong script bytes and wrong key commitment.

**Done when:**
- Tapscript `pk_h`/key handling uses x-only key representation where required.
- Script compilation for tapscript key fragments matches the intended tapscript miniscript semantics.

#### TODO-087 — Avoid shutting down on peer connection timeouts

**Where:** `src/bitcoin-node/services/ServerApp.swift:404`, `src/bitcoin-node/services/AutoConnectService.swift:67`

**What:** Outbound peer client services are added to the `ServiceGroup` with `failureTerminationBehavior: .gracefullyShutdownGroup`. The TODO notes that peer connection timeouts/failures should not bring down the whole node service group.

**Context:** Outbound peer connections are expected to fail occasionally due to unreachable hosts, timeouts, or protocol mismatches. Treating a single `P2PClient` failure as group-fatal makes RPC/manual connect and auto-connect brittle, especially when multiple peers are configured.

**Done when:**
- A peer connection failure/timeout is handled as a per-peer failure, not a node-wide graceful shutdown trigger.
- Node/RPC/auto-connect services continue running after an outbound peer fails.

**Resolution:** `P2PClient.run()` no longer throws: any failure of its connection (refused, timed out, reset, or a peer that breaks the framing rules) is logged and the peer removed. Both outbound client registrations, in `ServerApp.rpcConnect` and `AutoConnectService`, now use `failureTerminationBehavior: .ignore`, so a peer's failure can't shut down the service group. `NodeService.removePeer` now notifies disconnection subscribers only when it removes a peer, so the services can call it on every path that ends a connection without `AutoConnectService` counting a disconnection twice; `P2PService` does so after a connection's handlers finish, whatever ended them. `P2PClientTests` checks that `run()` returns and the peer is removed for a refused connection and for a peer on another network; `RemovePeerTests` checks the single notification.

#### TODO-088 — Throw coder errors instead of fatalError

**Where:** `src/bitcoin-node/nio/MessageCoder.swift:32`, `src/bitcoin-node/nio/MessageCoder.swift:36`

**What:** `MessageCoder.decode` currently prints "Malformed message" and returns `.continue` when `NetworkMessage` parsing fails, and it calls `fatalError()` when the checksum is invalid. Both cases should surface as decoder/channel errors instead of crashing or silently skipping bytes/state.

**Context:** P2P input is untrusted network data. Malformed payloads or bad checksums must not terminate the node process; they should be reported through SwiftNIO error handling so the connection/channel can be closed or handled by pipeline policy.

**Done when:**
- Malformed-message and checksum-failure paths throw or fire appropriate errors.
- No `fatalError()`/silent continue remains for invalid peer message framing in `MessageCoder`.

```swift
guard let message = try? NetworkMessage(messageData) else {
    throw MessageDecodingError.malformedMessage
}
guard message.isChecksumOk else {
    throw MessageDecodingError.invalidChecksum
}
```

**Resolution:** `MessageCoder.decode` throws a `MessageCoder.Error` instead of trapping or skipping: `invalidChecksum` for a bad checksum, `malformedMessage` when the message can't be parsed, and `payloadTooLarge` when the header announces more than `NetworkMessage.maxPayloadSize` (4,000,000 bytes, Bitcoin Core's `MAX_PROTOCOL_MESSAGE_LENGTH`), checked before the payload is waited for. `P2PService` and `P2PClient` catch it from the inbound stream, close that peer's connection and remove the peer; on the client side this also keeps the error from failing the service, which would shut down the node (TODO-087). `MessageCoderTests` covers each error and checks that it reaches the async inbound stream as a `MessageCoder.Error`.

#### TODO-091 — Extract signatures from signed PSBTs

**Where:** `src/bitcoin-psbt/PartiallySignedTx.swift:510`

**What:** `PartiallySignedTx` initialization from a `Transaction` preconditions that every input has an empty witness stack and empty scriptSig. This prevents constructing a PSBT view from an already-signed transaction and leaves signature extraction unimplemented.

**Context:** PSBT (BIP 174 workflow) is commonly built from unsigned transactions, but importing/signature extraction from signed transactions can be useful for analysis or conversion. The current preconditions enforce "unsigned only" behavior.

**Done when:**
- Initialization can either import signed transaction data into PSBT fields or reject it with a clear typed error.
- If import is supported, signatures/script data are extracted into the appropriate PSBT input fields instead of being discarded.

#### TODO-092 — Fail PSBT signer checks instead of preconditioning

**Where:** `src/bitcoin-psbt/PartiallySignedTx.swift:771`

**What:** `sign(input:using:)` traps with `preconditionFailure()` when neither witness UTXO nor non-witness UTXO data is available for the input. This is a runtime crash for invalid/incomplete PSBT state.

**Context:** Signing can be requested on PSBTs supplied by callers; missing prevout data is an input/state error, not an internal invariant that should crash the process. The method already throws `PartiallySignedTxError` for other signer checks.

**Done when:**
- Missing-prevout signing cases throw a typed `PartiallySignedTxError`.
- The precondition failure is removed from the signing path.

#### TODO-093 — Validate pubkeys in Hash160 preimages

**Where:** `src/bitcoin-psbt/PartiallySignedTx.swift:821`

**What:** In `finalize()`, the P2PKH branch contains commented-out logic intended to match `hash160Preimages` against the script's pubkey hash. The current code does not validate that a provided preimage/pubkey corresponds to the prevout script.

**Context:** PSBT inputs may include hash preimages; for P2PKH finalization, using an incorrect preimage/pubkey would produce an invalid final scriptSig. The commented code suggests the intended check, but it is incomplete and currently inactive.

**Done when:**
- P2PKH finalization validates hash160 preimages/pubkeys against the prevout script's hash.
- Invalid or missing matching preimage data is handled deterministically (error or non-finalization path, as appropriate).

#### TODO-094 — Remove test-only PSBT ordering

**Where:** `src/bitcoin-psbt/PartiallySignedTx.swift:856`, `src/bitcoin-psbt/PartiallySignedTx.swift:873`

**What:** When finalizing P2SH-multisig and P2SH-P2WSH-multisig inputs, partial signatures are sorted lexicographically by raw signature bytes before building the final script/witness. The TODO marks this ordering as test-only.

**Context:** Bitcoin script multisig signature ordering is governed by script semantics and signer/pubkey expectations, not lexical byte sorting of DER signatures. Sorting may make tests deterministic but can produce invalid finalization for real multisig inputs where signatures must match key order.

**Done when:**
- Finalization uses the correct signature ordering rule for the multisig script context.
- Test fixtures are updated so production code no longer depends on lexicographic signature sorting.

#### TODO-095 — Narrow VarInt bound for transport messages

**Where:** `src/bitcoin-crypto/codec/Binary/VarInt.swift:11`

**What:** `VarInt` accepts any `UInt64` value (including values larger than `Int.max` on 64-bit platforms when exposed as `Int`) and is used as the generic variable-integer codec. The TODO notes transport-message usage should enforce a narrower bound.

**Context:** Bitcoin P2P messages and some other Bitcoin encodings use compact size integers, but valid ranges differ by context (for example, message payload/vector sizes are practically bounded). An overly permissive decode can accept malformed or resource-abusive lengths before higher-level validation.

**Done when:**
- Transport/message decoding paths enforce an appropriate maximum `VarInt` value.
- Overlarge values are rejected with a decoding error instead of being accepted.

```swift
package init(rawValue: UInt64, max: UInt64 = .max) throws {
    guard rawValue <= max else { throw BinaryDecodingError.limitExceeded }
    self.rawValue = rawValue
}
```

**Resolution:** The 13 transport sites that converted peer-supplied compact sizes with `VarInt.value`, which traps above `Int.max`, now check them first. Counts are read with `VarInt.count(parsing:)`, which rejects a count larger than the bytes left in the message, since every element is at least one byte; the protocol limits (50,000 inventory items, 2,000 headers, 1,000 addresses) still apply after it. BIP152 differential indexes, in `getblocktxn` and in compact blocks' prefilled transactions, are read with `DifferentialIndex`, which rejects an index past 16 bits as Bitcoin Core does. `CompactSizeLimitTests` covers each message.
