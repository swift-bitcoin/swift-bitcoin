MASTER=$(bcutil hd-new "$SEED")
echo "$MASTER"
# Sample output:
# xprv9s21ZrQH143K41d2A2eXCJNC1HAqSsjk9yaJWQY3ZN97HhziqGerJabF9BXQy5BL37ZzMMKDLYDAmuJLtALYGbE7DbXxSS1pa4pVw1bv7Y9

bcutil hd-new -n testnet "$SEED"
# Sample output (same underlying key, test-network serialization prefix):
# tprv8ZgxMBicQKsPeprYpbW2MwzBKQb3gPmkVXVRNpxW3Ldb5JjopdzbpKxh4Mh4ySZeQZ6mMSvyVtnyEkr61NgV5eVhkEkG6njsVAZvNjFcouZ
