SIGNATURE=$(bcutil message-sign "$WIF" "Hello, Swift Bitcoin.")
echo "$SIGNATURE"
# Sample output (Base64-encoded recoverable signature; ECDSA signing is randomized):
# HzV7NOHbZMN3p4D7IFWSMJEF0ZZJJV2tVvu/DjrxfjrgWEwxPvEk52V9vcZjyz0j169w/IQxYUstOtmk39qtVfc=

# Expected error demo: passing the hex secret key instead of WIF fails:
bcutil message-sign "$SECRET_KEY" "Hello, Swift Bitcoin."
# Error: Invalid WIF-encoded secret key: secretKey
