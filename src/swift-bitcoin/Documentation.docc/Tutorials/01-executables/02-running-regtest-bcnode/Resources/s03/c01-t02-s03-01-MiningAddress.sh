SECRET_KEY=$(./.build/debug/bcutil ec-new)
PUBLIC_KEY=$(./.build/debug/bcutil ec-to-public "$SECRET_KEY")
MINING_ADDR=$(./.build/debug/bcutil ec-to-address -n regtest -s witnessV0 "$PUBLIC_KEY")

echo "$MINING_ADDR"
# Sample output (your address will be different):
# bcrt1q3a62h7dmdqjvj2pvkzllwuvnd0kwldrffw49v3
