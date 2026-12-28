import ArgumentParser

@main
struct SpendTool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "spendtool",
        abstract: "A tool for signing transactions with BitcoinWallet's TransactionSigner.",
        subcommands: [
            Spend.self,
            Multisig.self,
        ])
}
