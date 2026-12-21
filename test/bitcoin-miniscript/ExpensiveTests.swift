import Foundation
import Testing

extension Tag {
    /// Tests too slow for every run: stress tests at sizes far beyond what the regular tests cover.
    @Tag static var expensive: Self
}

extension Trait where Self == ConditionTrait {
    /// Runs the test only when the `SWIFT_BITCOIN_EXPENSIVE_TESTS` environment variable is set:
    /// `SWIFT_BITCOIN_EXPENSIVE_TESTS=1 swift test`.
    static var expensive: Self {
        .enabled(
            if: ProcessInfo.processInfo.environment["SWIFT_BITCOIN_EXPENSIVE_TESTS"] != nil,
            "Set SWIFT_BITCOIN_EXPENSIVE_TESTS=1 to run expensive tests")
    }
}
