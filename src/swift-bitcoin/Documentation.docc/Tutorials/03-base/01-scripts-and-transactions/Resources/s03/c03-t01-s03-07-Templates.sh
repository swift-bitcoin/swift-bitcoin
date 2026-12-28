swift run scripttool templates
# === Pay to public key hash (P2PKH) ===
# Assembly: OP_DUP OP_HASH160 751e76e8199196d454941c45d1b3a323f1433bd6 OP_EQUALVERIFY OP_CHECKSIG
# Hex: 76a914751e76e8199196d454941c45d1b3a323f1433bd688ac
# Template: payToPubkeyHash (20 hash bytes)
# === Pay to witness public key hash (P2WPKH) ===
# Assembly: 0 751e76e8199196d454941c45d1b3a323f1433bd6
# Hex: 0014751e76e8199196d454941c45d1b3a323f1433bd6
# Template: payToWitnessPubkeyHash (20 hash bytes)
# === Pay to taproot (P2TR) ===
# Assembly: 1 da4710964f7852695de2da025290e24af6d8c281de5a0b902b7135fd9fd74d21
# Hex: 5120da4710964f7852695de2da025290e24af6d8c281de5a0b902b7135fd9fd74d21
# Template: payToTaproot (output key da4710964f7852695de2da025290e24af6d8c281de5a0b902b7135fd9fd74d21)
# === Data carrier (OP_RETURN) ===
# Assembly: OP_RETURN 537769667420426974636f696e
# Hex: 6a0d537769667420426974636f696e
# Template: nullData
# === Bare 2-of-3 multisig ===
# Assembly: 2 0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798 02c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5 02f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9 3 OP_CHECKMULTISIG
# Hex: 52210279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f817982102c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee52102f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f953ae
# Template: payToMultisig (2 of 3)
# === Pay to script hash (P2SH wrapping multisig) ===
# Assembly: OP_HASH160 15fc0754e73eb85d1cbce08786fadb7320ecb8dc OP_EQUAL
# Hex: a91415fc0754e73eb85d1cbce08786fadb7320ecb8dc87
# Template: payToScriptHash (20 hash bytes)
# === Pay to witness script hash (P2WSH wrapping multisig) ===
# Assembly: 0 12c2ffbc6ec1cf5d746dfbd49b1063356212ea55f43023ffc0145934af20c572
# Hex: 002012c2ffbc6ec1cf5d746dfbd49b1063356212ea55f43023ffc0145934af20c572
# Template: payToWitnessScriptHash (32 hash bytes)
