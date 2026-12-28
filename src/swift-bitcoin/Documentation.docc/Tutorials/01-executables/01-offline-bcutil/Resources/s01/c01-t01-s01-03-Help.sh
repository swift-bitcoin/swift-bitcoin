.build/release/bcutil --help
# OVERVIEW: An all-purpose Bitcoin Utility.
#
# USAGE: bcutil <subcommand>
#        bcutil help
#        bcutil help <subcommand>
#        bcutil node help
#        bcutil node help <rpc-command>
#
# SUBCOMMANDS:
#   node (default)          Connects to a runing node and sends it an RPC command.
#   seed                    Generates a random seed (entropy) using the system's
#                           cryptographically secure algorithm.
#   ec-new                  Generates a new secret key suitable for ECDSA signing.
#   ec-to-public            Computes the public key corresponding to the provided
#                           secret key.
#   ec-to-address           Creates an address from the provided public key.
#   script-to-address       Generates an address from a script.
#   address-decode          Decodes a Bitcoin address into its basic components.
#   script-decode           Decodes a script into its assembly textual
#                           representation..
#   hd-new                  Generates a new HD wallet master key from seed.
#   hd-to-public            Converts a BIP32 extended key into its corresponding
#                           extended public key, also known as a neutered key.
#   hd-private              Derives a child HD (BIP32) private key from another
#                           HD private key.
#   hd-public               Derives a child HD (BIP32) public key from another HD
#                           public key.
#   mnemonic-new            Create a mnemonic seed (BIP39) from entropy.
#   mnemonic-to-seed        Convert a mnemonic phrase (BIP39) into a seed
#                           suitable for BIP32 master key generation.
#   ec-to-wif               Converts a raw private key to the Wallet Interchange
#                           Format (WIF).
#   wif-to-ec               Converts a secret key in the Wallet Interchange
#                           Format (WIF) to hex raw format.
#   message-sign            Signs a message with a private key.
#   message-verify          Verifies a message signature using an address.
#   create-transaction      Creates an unsigned raw transaction.
#   sign-transaction        Signs a transaction input using a private key.
#   db
#   chain
