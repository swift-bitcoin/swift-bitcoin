# Contribute to Swift Bitcoin

## Pull requests

It is best to fork the project first before implementing any new feature, improvement of bug fix.

It is also recommended to contact any member of the Swift Bitcoin [GitHub organization](https://github.com/orgs/swift-bitcoin/people) before investing significant time and effort on a development task. This is specially important for first contributors.

Look for issues tagged _Good First Issue_ or ask the team what would be a good area to start contributing. There's need for not only development contributions but also in the area of unit testing, documentation, product design, support, marketing and social media.

## Running tests

Run all test targets:

```sh
swift test
```

Run a specific test target or test:

```sh
swift test --filter BitcoinBaseTests
swift test --filter BitcoinCoreScriptTests
```

### External file-driven test vectors

Some tests consume large Bitcoin Core vectors that are not bundled in the repository. When the local data file is missing, these tests are skipped.

#### `BitcoinCoreScriptAssetsTests`

Uses Bitcoin Core's `script_assets_test.json` (from [`bitcoin-core/qa-assets`](https://github.com/bitcoin-core/qa-assets)).

```sh
curl -L -o /tmp/script_assets_test.json \
  https://raw.githubusercontent.com/bitcoin-core/qa-assets/refs/heads/main/unit_test_data/script_assets_test.json
SCRIPT_ASSETS_TEST_JSON=/tmp/script_assets_test.json swift test --filter BitcoinCoreScriptAssetsTests
```

### Expensive / performance tests

Some tests are disabled by default because they are slow. Enable them by setting `SWIFT_BITCOIN_EXPENSIVE_TESTS`:

```sh
SWIFT_BITCOIN_EXPENSIVE_TESTS=1 swift test
```

## Getting around the code base

### Generating DocC Documentation

Use the following command:

```sh
WWW_ROOT=~/Developer/CraigWrong/swiftbitcoin.org/static/docs tools/generate-docs.sh
```

On your website make sure to link to `/docs/documentation/bitcoin/`.
