PUBLIC_KEY=$(bcutil ec-to-public "$SECRET_KEY")
echo "$PUBLIC_KEY"
# Sample output (matches the sample secret key above):
# 021d343ad09c3dfa49b27bde12fe56c4ca2bb3b66e59948dbd784ce5fac3f9fa5e
