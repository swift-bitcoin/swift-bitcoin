WIF=$(bcutil ec-to-wif "$SECRET_KEY")
echo "$WIF"
# Sample output:
# L3KAmZsMYp1FvjYeGzyrA1MY2K9JZ9qsFLxMWZ5f3wA6Fu64XYfx

bcutil wif-to-ec "$WIF"
# Sample output (identical to $SECRET_KEY):
# b5d515d87fc2db49954e8bed274d34981fa0dfd3246aab54a1061919171a1b7c
