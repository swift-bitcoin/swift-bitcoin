import ArgumentParser

@main
struct Jointool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "jointool",
        abstract: "A tool for constructing a version 2 PSBT together, then signing and extracting it.",
        subcommands: [
            Build.self,
            Show.self,
            Sign.self,
            Finish.self,
        ])
}
