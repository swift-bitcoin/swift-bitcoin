#if Server // Requires swift-nio/swift-lmdb (DB/Node/Chain functionality), gated by the Server trait: unavailable on WebAssembly.
    import ArgumentParser

    struct DB: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "",
            discussion: """

                """,
            subcommands: [
                Stats.self, Drop.self, Duplicate.self,
            ],
            defaultSubcommand: Stats.self
        )

        @Option var path: String?
    }
#endif
