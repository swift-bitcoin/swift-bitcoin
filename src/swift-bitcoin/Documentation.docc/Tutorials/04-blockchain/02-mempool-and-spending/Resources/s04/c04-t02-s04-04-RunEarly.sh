swift run paytool pay --early
# (The service logs mining progress to stderr; the sample shows stdout only.)
# Chain height: 101
# Coinbase maturity: 100 blocks
# Coinbase txid: 489302fc5c4a745271331149937222f40bd6bc98c414806255cab53d3473f70d
# Value: 5000000000 sats at height 1
# Confirmations: 101 — mature: true
# Fresh coinbase txid: 87831fa93fedf8e1d05e080c9fe17256deb3ee1951ffd45680f335fe172b3e51
# Mempool: rejected (transactionCheckError((extension in BitcoinBlockchain):BitcoinBase.Transaction.ValidationError.prematureCoinbaseSpend))
