#!/bin/bash
# XcodeGen for a CI Mac: the maker's own ready build (Intel and Apple silicon), checked against the sum below. Homebrew has none for the Intel Macs and builds it
# there from source, 6 to 10 minutes each time; it is only the way out here. Sourced (`. Scripts/…`) where the same step goes on to use it.
set -euo pipefail
VERSION=2.49.1
SUM=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
DIR="${RUNNER_TEMP:-/tmp}/xcodegen-$VERSION"
if curl -fsSL --retry 3 --max-time 90 -o "$DIR.zip" "https://github.com/yonaskolb/XcodeGen/releases/download/$VERSION/xcodegen.zip" \
  && echo "$SUM  $DIR.zip" | shasum -a 256 -c - && unzip -qo "$DIR.zip" -d "$DIR" && "$DIR/xcodegen/bin/xcodegen" --version; then
  echo "$DIR/xcodegen/bin" >> "$GITHUB_PATH"
  export PATH="$DIR/xcodegen/bin:$PATH"
else
  brew install xcodegen
fi
