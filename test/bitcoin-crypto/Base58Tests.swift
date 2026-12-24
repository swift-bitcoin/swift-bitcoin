import BitcoinCrypto
import Foundation
import Testing

/// Performance tests run only when `SWIFT_BITCOIN_EXPENSIVE_TESTS` is set: `SWIFT_BITCOIN_EXPENSIVE_TESTS=1 swift test`.
private let performanceTestsDisabled = ProcessInfo.processInfo.environment["SWIFT_BITCOIN_EXPENSIVE_TESTS"] == nil

extension Tag {
    @Tag static var performanceTest: Self
}

struct Base58Tests {
    /// Verifies fix for bug #263
    @Test func base58Decoding() throws {
        let data = [UInt8](hex: "00df4bdfc1f4a0eb9d08a22598c69a15c9989adc86")!
        let encoded = Base58.encode(data, includesChecksum: false)
        #expect(encoded == "147S3jgXCFakX9TNMFWS9KQPWcpU5")
        let decoded = try Base58.decode(encoded, includesChecksum: false)
        #expect(decoded == data)
    }

    @Test(.tags(.performanceTest), .disabled(if: performanceTestsDisabled))
    func measureEncoding() throws {
        let data = [UInt8](hex: "00df4bdfc1f4a0eb9d08a22598c69a15c9989adc86")!
        let clock = ContinuousClock()
        let encodingTime = clock.measure {
            for _ in 0..<100_000 {
                _ = Base58.encode(data, includesChecksum: false)
            }
        }
        print("Encoding Time: \(encodingTime)") // 2.452340584 seconds
        let encoded = Base58.encode(data, includesChecksum: false)
        let decodingTime = clock.measure {
            for _ in 0..<100_000 {
                _ = try? Base58.decode(encoded, includesChecksum: false)
            }
        }
        print("Decoding Time: \(decodingTime)") // 2.371540625 seconds
        // Legacy BigUInt implementation - Encoding time: 13.767651667 seconds
        // Legacy BigUInt implementation - Decoding time: 5.773489916999999 seconds
    }
}
