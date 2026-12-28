./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 \
    generate-to-address 3 "$MINING_ADDR"
# Sample output (your block hashes will be different):
# [
#   "68f91f451b34400bed167d86c377427a6c09fd8782a0efebdc25baef8da70d24",
#   "23efd110a7c8e64cd0172d5906f400ed27a8c6d17fd15539abcce2d1ac5c7861",
#   "6e003ef5e3d163a0b34671dcb2e23e0f9304a423afc1be2c774ddab0a30cd1d1"
# ]
