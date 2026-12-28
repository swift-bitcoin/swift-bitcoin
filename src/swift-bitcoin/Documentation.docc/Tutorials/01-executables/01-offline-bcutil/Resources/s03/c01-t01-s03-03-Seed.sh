SEED=$(bcutil mnemonic-to-seed "$MNEMONIC")
echo "$SEED"
# Sample output (64 bytes = 128 hex characters):
# d3c81ab71aa746d0d832714c812a0de9ef1653e025e4347e54478a748b2759a1aef9d99b29523c43e7b8bd92514c64a604e085c5129717b5f73d696eeb9bb26d

# Adding a passphrase derives a completely different seed:
bcutil mnemonic-to-seed --passphrase "toy-passphrase" "$MNEMONIC"
