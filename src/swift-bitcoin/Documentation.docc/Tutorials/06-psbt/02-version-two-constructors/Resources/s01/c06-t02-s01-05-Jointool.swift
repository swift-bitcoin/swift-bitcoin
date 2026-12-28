import ArgumentParser

@main
struct Jointool: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "jointool",
        abstract: "A tool for constructing a version 2 PSBT together, then signing and extracting it.",
        subcommands: []
    )
}
