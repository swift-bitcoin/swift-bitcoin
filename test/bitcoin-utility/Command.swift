#if Server // Exercises Server-trait (swift-nio et al.) functionality: unavailable on WebAssembly.
    import ArgumentParser
    import Testing

    @testable import BitcoinUtility

    @Test func defaultCommand() throws {
        var maybeCommand = (any ParsableCommand)?.none
        #expect(throws: Never.self) {
            maybeCommand = try BitcoinUtility.parseAsRoot([""])
        }
        try #require(maybeCommand != nil)
        guard let command = maybeCommand else {
            Issue.record()
            return
        }
        guard var defaultCommand = command as? SendCommand else {
            Issue.record()
            return
        }
        #expect(throws: Never.self) {
            try defaultCommand.validate()
        }
    }
#endif
