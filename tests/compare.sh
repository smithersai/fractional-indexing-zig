#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp tests/compare.mjs tests/compare.zig "$tmp/"
cd "$tmp"
curl -fsSL --retry 3 https://registry.npmjs.org/fractional-indexing/-/fractional-indexing-3.4.0.tgz -o reference.tgz
test "$(openssl dgst -sha512 -binary reference.tgz | openssl base64 -A)" = '8J3glhz2rrpKG6KmI7wmJo3zH1VjeOpN+vTJSw1fOyO+Viqq3zX6/5NGh6oaZB2qIAYdOYuu5Dz9xp4faOO0Pg=='
tar xzf reference.tgz
node compare.mjs
zig test --dep fractional_indexing -Mroot=compare.zig -Mfractional_indexing="$root/src/root.zig"
