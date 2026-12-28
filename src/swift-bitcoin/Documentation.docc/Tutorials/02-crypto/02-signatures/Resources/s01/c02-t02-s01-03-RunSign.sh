keytool sign-message --secret-key=$SECRET_KEY "Hello, Swift Bitcoin."
# Sample output (deterministic for a given key; yours will differ):
# ECDSA signature: 3044022078ec7866797de66a13b8ec9e68ee81ee53e7add7d719bcacbecb906563f8bb80022056730a2e44089656b3ddf196d2248e8817b53cb6fa0c57654bdd89c64ef9eb7a

# Store it for the next steps:
SIGNATURE=$(keytool sign-message --secret-key=$SECRET_KEY "Hello, Swift Bitcoin.")
