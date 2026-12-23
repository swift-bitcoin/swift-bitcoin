public import struct BitcoinBase.Amount
public import struct BitcoinBase.Script
public import struct BitcoinBase.Transaction

extension Transaction {
    /// What makes a network's genesis transaction, the coinbase of its first block, unique.
    package struct GenesisParams: Sendable {
        package init(timestampMessage: String, reward: Amount, outputScript: Script) {
            self.timestampMessage = timestampMessage
            self.reward = reward
            self.outputScript = outputScript
        }

        package let timestampMessage: String
        package let reward: Amount
        package let outputScript: Script
    }

    /// The coinbase transaction of a network's first block.
    package static func genesis(_ params: GenesisParams) -> Self {
        let genesisTx = Transaction(
            version: .v1,
            ins: [
                .init(
                    outpoint: .coinbase,
                    sequence: .final,
                    script: .init([
                        .pushBytes([0xff, 0xff, 0x00, 0x1d]),
                        .pushBytes([0x04]),
                        .encodeMinimally(Array(params.timestampMessage.utf8)),
                    ]))
            ],
            outs: [
                .init(value: params.reward, script: params.outputScript)
            ])
        return genesisTx
    }
}
