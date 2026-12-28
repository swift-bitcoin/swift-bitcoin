import ArgumentParser

@main
struct Desctool: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "desctool",
        abstract: "A tool for reading, deriving and inferring output descriptors.",
        subcommands: []
    )
}
