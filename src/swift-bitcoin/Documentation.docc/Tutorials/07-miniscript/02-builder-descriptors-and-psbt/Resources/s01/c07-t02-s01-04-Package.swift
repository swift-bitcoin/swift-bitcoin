// swift-tools-version: 6.4.2
import PackageDescription

let package = Package(
    name: "BitcoinMiniscriptTool",
    platforms: [.macOS(.v27)],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.2.0"),
        .package(url: "https://github.com/swift-bitcoin/swift-bitcoin", from: "0.1.0"),
    ],
    targets: [
        .executableTarget(
            name: "mstool",
            dependencies: [
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "BitcoinMiniscriptBuilder", package: "swift-bitcoin"),
                .product(name: "BitcoinMiniscript", package: "swift-bitcoin"),
                .product(name: "BitcoinWallet", package: "swift-bitcoin"),
                .product(name: "BitcoinPSBT", package: "swift-bitcoin"),
                .product(name: "BitcoinBase", package: "swift-bitcoin"),
                .product(name: "BitcoinCrypto", package: "swift-bitcoin"),
            ]
        )
    ]
)
