import ArgumentParser

@main
struct KeyTool: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "keytool",
        abstract: "A tool for exploring mnemonics, HD keys and Bitcoin addresses.",
        subcommands: []
    )
}
