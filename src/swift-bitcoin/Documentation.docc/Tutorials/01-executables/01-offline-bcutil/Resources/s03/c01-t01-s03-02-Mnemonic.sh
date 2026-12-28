MNEMONIC=$(bcutil mnemonic-new "$ENTROPY")
echo "$MNEMONIC"
# Sample output:
# found rose thing enforce ethics food canvas tooth atom huge cactus earth

# Expected error demo: BIP39 allows only 16, 20, 24, 28 or 32 bytes of entropy.
bcutil mnemonic-new 000000000000000000000000000000
# Error: Invalid value: entropy / language
