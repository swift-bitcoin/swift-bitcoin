// swift-tools-version: 6.4.2
import CompilerPluginSupport
import PackageDescription

let swiftSettings: [SwiftSetting] = [
    .strictMemorySafety(),
    .treatWarning("StrictLanguageFeatures", as: .error),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("ImmutableWeakCaptures"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("InternalImportsByDefault"),
]

let package = Package(
    name: "swift-bitcoin",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .visionOS(.v27),
        //.watchOS(.v26),
    ],
    products: [
        .library(name: "Bitcoin", targets: ["Bitcoin"]),
        .library(name: "BitcoinRPC", targets: ["BitcoinRPC"]),
        .library(name: "BitcoinTransport", targets: ["BitcoinTransport"]),
        .library(name: "BitcoinBlockchain", targets: ["BitcoinBlockchain"]),
        .library(name: "BitcoinPSBT", targets: ["BitcoinPSBT"]),
        .library(name: "BitcoinWallet", targets: ["BitcoinWallet"]),
        .library(name: "BitcoinMiniscriptBuilder", targets: ["BitcoinMiniscriptBuilder"]),
        .library(name: "BitcoinMiniscript", targets: ["BitcoinMiniscript"]),
        .library(name: "BitcoinBase", targets: ["BitcoinBase"]),
        .library(name: "BitcoinCrypto", targets: ["BitcoinCrypto"]),
        .executable(name: "bcnode", targets: ["BitcoinNode"]),
        .executable(name: "bcutil", targets: ["BitcoinUtility"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-distributed-tracing.git", from: "1.6.0"),
        .package(url: "https://github.com/apple/swift-log.git", from: "1.0.0"),
        .package(url: "https://github.com/apple/swift-metrics.git", from: "2.0.0"),
        .package(url: "https://github.com/apple/swift-system-metrics", from: "1.0.0"),
        .package(url: "https://github.com/swift-otel/swift-otel", from: "1.0.0"),
        .package(url: "https://github.com/apple/swift-profile-recorder.git", .upToNextMinor(from: "0.3.0")),
        .package(url: "https://github.com/swift-bitcoin/secp256k1", from: "0.0.0"),
        .package(url: "https://github.com/swift-bitcoin/swift-lmdb", from: "6.2.1"),
        .package(url: "https://github.com/swiftlang/swift-docc-plugin", from: "1.0.0"),
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.0.0"),
        .package(
            url: "https://github.com/apple/swift-configuration",
            from: "1.0.0",
            traits: [
                .defaults,
                "CommandLineArguments",
            ]
        ),
        .package(url: "https://github.com/apple/swift-binary-parsing", .upToNextMinor(from: "0.0.1")),
        .package(url: "https://github.com/apple/swift-collections", from: "1.0.0"),
        .package(url: "https://github.com/apple/swift-atomics.git", from: "1.0.0"),
        .package(url: "https://github.com/apple/swift-async-algorithms", from: "1.0.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "5.0.0"),
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "603.0.0"..<"604.0.0"),
        .package(url: "https://github.com/swift-server/swift-service-lifecycle.git", from: "2.0.0"),
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.0.0"),
        .package(url: "https://github.com/apple/swift-nio-extras.git", from: "1.0.0"),
    ],
    targets: [
        // Exposed libraries
        .target(
            name: "Bitcoin",
            dependencies: [
                "BitcoinTransport",
                "BitcoinBlockchain",
                "BitcoinMiniscript",
                "BitcoinPSBT",
                "BitcoinWallet",
                "BitcoinBase",
                "BitcoinCrypto",
            ],
            path: "src/bitcoin",
            swiftSettings: swiftSettings
        ),
        // Documentation only: package-wide articles and tutorials. No product; not part of the public API.
        .target(
            name: "SwiftBitcoin",
            path: "src/swift-bitcoin",
            swiftSettings: swiftSettings
        ),
        .target(
            name: "BitcoinRPC",
            dependencies: [
                "BitcoinTransport",
                "BitcoinBlockchain",
                "BitcoinWallet",
                "BitcoinBase",
                "BitcoinCrypto",
                "JSONRPC",
            ],
            path: "src/bitcoin-rpc",
            swiftSettings: swiftSettings
        ),
        .target(
            name: "BitcoinTransport",
            dependencies: [
                "BitcoinBlockchain",
                "BitcoinBase",
                "BitcoinCrypto",
                .product(name: "Tracing", package: "swift-distributed-tracing"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "Metrics", package: "swift-metrics"),
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms"),
                .product(name: "BinaryParsing", package: "swift-binary-parsing"),
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            path: "src/bitcoin-transport",
            swiftSettings: swiftSettings
        ),
        .target(
            name: "BitcoinBlockchain",
            dependencies: [
                "BitcoinBase",
                "BitcoinCrypto",
                .product(name: "LMDB", package: "swift-lmdb"),
                .product(name: "Tracing", package: "swift-distributed-tracing"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "Metrics", package: "swift-metrics"),
                .product(name: "Collections", package: "swift-collections"),
                .product(name: "Atomics", package: "swift-atomics"),
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms"),
                .product(name: "BinaryParsing", package: "swift-binary-parsing"),
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "_NIOFileSystem", package: "swift-nio"),
            ],
            path: "src/bitcoin-blockchain",
            swiftSettings: swiftSettings
        ),
        .target(
            name: "BitcoinPSBT",
            dependencies: [
                "BitcoinWallet",
                "BitcoinMiniscript",
                "BitcoinBase",
                "BitcoinCrypto",
                .product(name: "BinaryParsing", package: "swift-binary-parsing"),
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            path: "src/bitcoin-psbt",
            swiftSettings: swiftSettings
        ),
        .target(
            name: "BitcoinWallet",
            dependencies: [
                "BitcoinBase",
                "BitcoinMiniscript",
                "BitcoinCrypto",
                .product(name: "BinaryParsing", package: "swift-binary-parsing"),
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            path: "src/bitcoin-wallet",
            swiftSettings: swiftSettings
        ),
        .target(
            name: "BitcoinMiniscript",
            dependencies: [
                "BitcoinMiniscriptCore",
                "BitcoinBase",
                "BitcoinCrypto",
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            path: "src/bitcoin-miniscript",
            swiftSettings: swiftSettings
        ),
        // The Miniscript DSL and the `#miniscript` macro. Not part of the `Bitcoin` umbrella: its fragment types, such as
        // `SHA256` and `Hash160`, share names with BitcoinCrypto's and BitcoinBase's types.
        .target(
            name: "BitcoinMiniscriptBuilder",
            dependencies: [
                "BitcoinMiniscript",
                "BitcoinMiniscriptCore",
                "BitcoinMiniscriptMacros",
                "BitcoinBase",
                "BitcoinCrypto",
            ],
            path: "src/bitcoin-miniscript-builder",
            swiftSettings: swiftSettings
        ),
        // Miniscript parsing and type rules without Bitcoin dependencies, shared with the `#miniscript` macro.
        .target(
            name: "BitcoinMiniscriptCore",
            path: "src/bitcoin-miniscript-core",
            swiftSettings: swiftSettings
        ),
        .macro(
            name: "BitcoinMiniscriptMacros",
            dependencies: [
                "BitcoinMiniscriptCore",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
            ],
            path: "src/bitcoin-miniscript-macros",
            swiftSettings: swiftSettings
        ),
        .target(
            name: "BitcoinBase",
            dependencies: [
                "BitcoinCrypto",
                .product(name: "BinaryParsing", package: "swift-binary-parsing"),
            ],
            path: "src/bitcoin-base",
            swiftSettings: swiftSettings
        ),
        .target(
            name: "BitcoinCrypto",
            dependencies: [
                .product(name: "CSECP256K1", package: "secp256k1"),
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "BinaryParsing", package: "swift-binary-parsing"),
            ],
            path: "src/bitcoin-crypto",

            swiftSettings: swiftSettings + [.enableExperimentalFeature("SafeInteropWrappers")]
        ),
        // Internal libraries
        .target(
            name: "NIOJSONRPC",
            dependencies: [
                .product(name: "NIOCore", package: "swift-nio")
            ],
            path: "src/nio-json-rpc",
            swiftSettings: swiftSettings
        ),
        .target(
            name: "JSONRPC",
            path: "src/json-rpc",
            swiftSettings: swiftSettings
        ),

        // Tests
        .testTarget(
            name: "BitcoinUtilityTests",
            dependencies: [
                "BitcoinUtility",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            path: "test/bitcoin-utility",
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "BitcoinNodeTests",
            dependencies: [
                "BitcoinTransport",
                "BitcoinNode",
                "BitcoinBlockchain",
                "BitcoinCrypto",
                .product(name: "Logging", package: "swift-log"),
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOEmbedded", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
            ],
            path: "test/bitcoin-node",
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "BitcoinTests",
            dependencies: [
                "Bitcoin",
                "BitcoinBlockchain",
                "BitcoinWallet",
                "BitcoinBase",
                "BitcoinCrypto",
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "_NIOFileSystem", package: "swift-nio"),
            ],
            path: "test/bitcoin",
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "BitcoinRPCTests",
            dependencies: [
                "BitcoinRPC",
                "BitcoinTransport",
                "BitcoinBlockchain",
                "BitcoinCrypto",
                "JSONRPC",
            ],
            path: "test/bitcoin-rpc",
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "BitcoinTransportTests",
            dependencies: [
                "BitcoinTransport",
                "BitcoinWallet",
                "BitcoinBlockchain",
                "BitcoinBase",
                "BitcoinCrypto",
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms"),
                .product(name: "BinaryParsing", package: "swift-binary-parsing"),
            ],
            path: "test/bitcoin-transport",
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "BitcoinBlockchainTests",
            dependencies: [
                "BitcoinBlockchain",
                "BitcoinBase",
                "BitcoinCrypto",
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms"),
                .product(name: "_NIOFileSystem", package: "swift-nio"),
            ],
            path: "test/bitcoin-blockchain",
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "BitcoinPSBTTests",
            dependencies: [
                "BitcoinPSBT",
                "BitcoinWallet",
                "BitcoinMiniscript",
                "BitcoinBase",
                "BitcoinCrypto",
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            path: "test/bitcoin-psbt",
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "BitcoinWalletTests",
            dependencies: [
                "BitcoinWallet",
                "BitcoinMiniscript",
                "BitcoinBase",
                "BitcoinCrypto",
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            path: "test/bitcoin-wallet",
            resources: [.copy("data")],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "BitcoinMiniscriptTests",
            dependencies: [
                "BitcoinMiniscript",
                "BitcoinMiniscriptCore",
                "BitcoinBase",
                "BitcoinCrypto",
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            path: "test/bitcoin-miniscript",
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "BitcoinMiniscriptBuilderTests",
            dependencies: [
                "BitcoinMiniscriptBuilder",
                "BitcoinMiniscript",
                "BitcoinMiniscriptCore",
                "BitcoinBase",
                "BitcoinCrypto",
            ],
            path: "test/bitcoin-miniscript-builder",
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "BitcoinMiniscriptMacrosTests",
            dependencies: [
                "BitcoinMiniscriptMacros",
                "BitcoinMiniscriptCore",
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacrosGenericTestSupport", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
            ],
            path: "test/bitcoin-miniscript-macros",
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "BitcoinCryptoTests",
            dependencies: [
                "BitcoinCrypto",
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            path: "test/bitcoin-crypto",
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "BitcoinBaseTests",
            dependencies: [
                "BitcoinBase",
                "BitcoinCrypto",
                .product(name: "BinaryParsing", package: "swift-binary-parsing"),
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            path: "test/bitcoin-base",
            resources: [.copy("data")],
            swiftSettings: swiftSettings
        ),
        .plugin(
            name: "CopyConfigSources",
            capability: .buildTool,
            path: "plugin/copy-config-sources"
        ),
        .plugin(
            name: "GenerateContributors",
            capability: .command(
                intent: .custom(
                    verb: "generate-contributors",
                    description: "Generates the CONTRIBUTORS.txt file based on Git logs"
                ),
                permissions: [
                    .writeToPackageDirectory(reason: "This command write the new CONTRIBUTORS.txt to the source root.")
                ]
            ),
            path: "plugin/generate-contributors"
        ),
        .plugin(
            name: "GenerateMiniscriptWrapperMashups",
            capability: .command(
                intent: .custom(
                    verb: "generate-miniscript-wrapper-mashups",
                    description: "Generates mashups of Miniscript wrappers (identities) in `WrapperCombinations.swift`"
                ),
                permissions: [
                    .writeToPackageDirectory(
                        reason: "This command writes generated source code to the source directory."
                    )
                ]
            ),
            path: "plugin/generate-miniscript-wrapper-mashups"
        ),
        .executableTarget(
            name: "BitcoinNode",
            dependencies: [
                "BitcoinRPC",
                "BitcoinTransport",
                "BitcoinBlockchain",
                "BitcoinBase",
                "BitcoinCrypto",
                "NIOJSONRPC",
                "JSONRPC",
                .product(name: "Instrumentation", package: "swift-distributed-tracing"),
                .product(name: "Tracing", package: "swift-distributed-tracing"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "Metrics", package: "swift-metrics"),
                .product(name: "SystemMetrics", package: "swift-system-metrics"),
                .product(name: "OTel", package: "swift-otel"),
                .product(name: "ProfileRecorderServer", package: "swift-profile-recorder"),
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms"),
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "Configuration", package: "swift-configuration"),
                .product(name: "ServiceLifecycle", package: "swift-service-lifecycle"),
                .product(name: "UnixSignals", package: "swift-service-lifecycle"),
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "NIOFoundationCompat", package: "swift-nio"),
                .product(name: "NIOFoundationEssentialsCompat", package: "swift-nio"),
                .product(name: "NIOExtras", package: "swift-nio-extras"),
                .product(name: "BinaryParsing", package: "swift-binary-parsing"),
                .product(name: "_NIOFileSystem", package: "swift-nio"),
            ],
            path: "src/bitcoin-node",
            resources: [.copy("dummy")],
            swiftSettings: swiftSettings,
            plugins: [.plugin(name: "CopyConfigSources")]
        ),
        .executableTarget(
            name: "BitcoinUtility",
            dependencies: [
                "BitcoinTransport",
                "BitcoinBlockchain",
                "BitcoinWallet",
                "BitcoinBase",
                "BitcoinCrypto",
                "NIOJSONRPC",
                "JSONRPC",
                .product(name: "LMDB", package: "swift-lmdb"),
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "NIOFoundationCompat", package: "swift-nio"),
                .product(name: "NIOFoundationEssentialsCompat", package: "swift-nio"),
                .product(name: "_NIOFileSystem", package: "swift-nio"),
            ],
            path: "src/bitcoin-utility",
            swiftSettings: swiftSettings
        ),
    ]
)
