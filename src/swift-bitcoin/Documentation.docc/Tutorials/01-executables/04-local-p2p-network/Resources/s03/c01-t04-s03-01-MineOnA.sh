MINING_ADDR=$(./.build/debug/bcutil ec-to-address -n regtest -s witnessV0 \
    "$(./.build/debug/bcutil ec-to-public "$(./.build/debug/bcutil ec-new)")")

./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 \
    generate-to-address 1 "$MINING_ADDR"
# Sample output (your block hash will be different):
# [
#   "4aebcc7e6606c450935c8de91ce9694d7a513989ca38b5301790b12285d5a8db"
# ]
