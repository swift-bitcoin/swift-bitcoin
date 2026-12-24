public import struct BitcoinBase.FeeRate
public import struct BitcoinBase.Transaction

extension BlockchainService {
    /// How a blockchain service stores its data and which transactions its mempool accepts.
    public struct Config: Sendable {
        /// Where to read and store data from.
        ///
        /// Data includes databases containing indices as well as block files which include undo information.
        public enum DataLocation: Sendable {
            /// In-memory only storage. No persistence.
            case inMemory

            /// Default data directory.
            case defaultPath

            /// Custom data directory.
            case custom(path: String)
        }

        /// Creates a configuration.
        ///
        /// - Parameters:
        ///   - dataLocation: Where to read and store data from.
        ///   - minRelayFeeRate: The lowest fee rate of transactions the mempool accepts.
        public init(
            dataLocation: Config.DataLocation = .inMemory, minRelayFeeRate: FeeRate = Transaction.defaultMinRelayFee
        ) {
            self.dataLocation = dataLocation
            self.minRelayFeeRate = minRelayFeeRate
        }

        let dataLocation: DataLocation

        /// The lowest fee rate of transactions the mempool accepts (Bitcoin Core's `-minrelaytxfee`).
        ///
        /// A transaction whose fee is below this rate for its virtual size, sigops counted, is rejected with
        /// ``TransactionValidationError/feeTooLow``. Nodes advertise it to peers in BIP133 `feefilter` messages.
        /// Defaults to ``BitcoinBase/Transaction/defaultMinRelayFee``.
        public let minRelayFeeRate: FeeRate

        /// Maximum number of attempts to hit the difficulty target when generating blocks.
        public static let defaultMaxTries = 1_000_000
    }
}
