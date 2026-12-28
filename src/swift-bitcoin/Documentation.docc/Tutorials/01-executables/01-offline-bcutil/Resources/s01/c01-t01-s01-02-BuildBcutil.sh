# Skip the clone command if you already have a local checkout; just cd into it.
git clone https://github.com/swift-bitcoin/swift-bitcoin.git
cd swift-bitcoin

swift build -c release --product bcutil
# After compilation finishes (which can take several minutes on the first build):
# Build complete! (…)
