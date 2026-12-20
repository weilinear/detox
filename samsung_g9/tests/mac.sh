#!/bin/zsh -f
set -eu
cd "${0:A:h:h}"
mkdir -p macos/build
xcrun clang -arch arm64 -mmacosx-version-min=13.0 -O2 -Wall -Wextra -Werror \
    -fobjc-arc -framework Cocoa -framework IOKit tests/mac.m -o macos/build/test-g9
./macos/build/test-g9
