bcutil ec-to-address --network regtest "$PUBLIC_KEY"
# mrFPQHeR97EVqzqHbYF5nGUFCr9DBnNxTY

bcutil ec-to-address -n regtest -s witnessV0 "$PUBLIC_KEY"
# bcrt1qwkm6lk9uh5m76jxx0eftk0c36jxwjfayk8dgc0

bcutil ec-to-address -n testnet -s witnessV0 "$PUBLIC_KEY"
# tb1qwkm6lk9uh5m76jxx0eftk0c36jxwjfay5w590x

bcutil ec-to-wif -n regtest "$SECRET_KEY"
# cTgAEUsCyshX6B1ufQnyXKrbeYSiDbwZKP6pcyYAZ3p6We9tAXUY
