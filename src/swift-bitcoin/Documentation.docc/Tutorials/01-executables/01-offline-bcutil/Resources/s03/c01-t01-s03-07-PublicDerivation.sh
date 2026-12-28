# Neuter the hardened child (m/0') to get its extended public key.
ACCOUNT_XPUB=$(bcutil hd-to-public "$ACCOUNT_KEY")

# Derive child 1 from the extended public key (non-hardened).
FROM_PUBLIC=$(bcutil hd-public --index 1 "$ACCOUNT_XPUB")

# Derive child 1 from the extended private key, then neuter it.
FROM_PRIVATE=$(bcutil hd-to-public "$(bcutil hd-private --index 1 "$ACCOUNT_KEY")")

echo "$FROM_PUBLIC"
echo "$FROM_PRIVATE"
[ "$FROM_PUBLIC" = "$FROM_PRIVATE" ] && echo "Keys match!"
# Both lines print the same xpub:
# xpub6ARckoUwrdDYpvEmpryq2AVkyFhZUHXcnXvk47YJdZFfBsNDcth9mY9KSCcGtdyfqbn8823ioP9xrSrYwSAZiHtjW8fYHXAgXHsBzHttTsz
# Keys match!
