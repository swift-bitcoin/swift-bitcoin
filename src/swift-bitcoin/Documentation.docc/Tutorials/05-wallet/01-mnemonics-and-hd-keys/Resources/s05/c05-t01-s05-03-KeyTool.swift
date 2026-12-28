import ArgumentParser

@main
struct KeyTool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "keytool",
        abstract: "A tool for exploring mnemonics, HD keys and Bitcoin addresses.",
        subcommands: [
            Mnemonic.self,
            Master.self,
            Derive.self,
            Addresses.self,
        ])
}
