./.build/debug/bcnode help start
# OVERVIEW: Launch a Bitcoin node instance.
# 
# USAGE: bcnode start <options>
# 
# OPTIONS:
#   --config-path <config-path>
#                           The absolute path the directory containing Swift
#                           Bitcoin's configuration file(s). (default:
#                           /Users/d/.swift-bitcoin)
#   --network <network>     The P2P network to connect to. Defaults to what's
#                           specified in the configuration file. (default:
#                           mainnet)
#   --signet-challenge <signet-challenge>
#                           Serialized script for seeding signet, in hexadecimal
#                           format.
#   --rpc-host <rpc-host>   The address to bind the RPC server to.
#   --rpc-port <rpc-port>   The TCP port number to bind the server instance to.
#                           Default's to network's default port (8332 for mainnet)
#   --data-location <data-location>
#                           Use in-memory for ephemeral in-memory data. Use
#                           default-path for storing data in the default location
#                           (will be created if it does not yet exist) or use
#                           "custom(path)" to specify a custom path
#   --bind <bind>           Listen for incoming connections on the peer-to-peer
#                           network at the speficied "address:port".
#   --connect <connect>     Connect to specified remote peers automatically on
#                           startup.
#   --auto-connect <auto-connect>
#                           Connect to randomly selected public peers
#                           automatically on startup. (default: true)
#   --log-level <log-level> Log level.
#   --metrics [<metrics>]   Enable metrics with default settings (default as
#                           flag: true)
#   --metrics-endpoint <metrics-endpoint>
#                           Metrics Open Telemetry (OTel) conenction endpoint
#   --enable-profiling [<enable-profiling>]
#                           Enable remote profiling (default as flag: true)
#   --tracing-endpoint <tracing-endpoint>
#                           Distributed tracing Open Telemetry (OTel) conenction
#                           endpoint
#   --logging-endpoint <logging-endpoint>
#                           Logging Open Telemetry (OTel) conenction endpoint
#   --min-relay-fee-rate <min-relay-fee-rate>
#                           Lowest fee rate of transactions to relay, in satoshis
#                           per 1,000 virtual bytes (default: 100)
#   --version               Show the version.
#   -h, --help              Show help information.
# 
