bcutil message-verify "$LEGACY_ADDR" "$SIGNATURE" "Hello, Swift Bitcoin."
# true

# Change even a single character of the message:
bcutil message-verify "$LEGACY_ADDR" "$SIGNATURE" "Hello, Swift Bitcoin!"
# false

# Expected error demo: non-legacy addresses are rejected by message-verify:
SW_ADDR=$(bcutil ec-to-address -s witnessV0 "$PUBLIC_KEY")
bcutil message-verify "$SW_ADDR" "$SIGNATURE" "Hello, Swift Bitcoin."
# Error: Invalid P2PKH address: address
