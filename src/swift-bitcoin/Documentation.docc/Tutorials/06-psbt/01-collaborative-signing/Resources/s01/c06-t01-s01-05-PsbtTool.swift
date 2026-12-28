import ArgumentParser

@main
struct PsbtTool: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "psbttool",
        abstract: "A tool for the collaborative PSBT workflow: create, sign, combine.",
        subcommands: []
    )
}
