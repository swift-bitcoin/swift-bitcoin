import ArgumentParser

@main
struct Desctool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "desctool",
        abstract: "A tool for reading, deriving and inferring output descriptors.",
        subcommands: [
            Parse.self,
            Derive.self,
            Watch.self,
            Decode.self,
        ])
}
