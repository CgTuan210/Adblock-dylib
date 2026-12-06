#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
bash -n scripts/build.sh
bash -n scripts/test.sh
python3 -m unittest discover -s tests -p 'test_*.py'
cc -std=c11 -Wall -Wextra -Werror -pedantic -fsanitize=address,undefined -g -Isrc tests/rules_test.c -o build/rules-sanitized
./build/rules-sanitized
cc -std=c11 -Wall -Wextra -Werror -pedantic -O2 -Isrc tests/rules_test.c -o build/rules-optimized
./build/rules-optimized
if [[ "$(uname -s)" == Darwin ]]; then
  xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror -framework Foundation tests/foundation_test.m -o build/foundation-test
  ./build/foundation-test
fi
