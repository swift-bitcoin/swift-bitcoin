MINING_ADDR=$(./.build/debug/bcutil ec-to-address -n regtest -s witnessV0 \
    "$(./.build/debug/bcutil ec-to-public "$(./.build/debug/bcutil ec-new)")")

./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 \
    generate-to-address 1 "$MINING_ADDR"
# Sample output (your block hash will be different):
# [
#   "6ceb447328d223aa6e6e52e5860aaf443b7c7c768f989e525fbf7cdda5b451d0"
# ]
