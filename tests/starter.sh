#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp examples/insert.zig "$tmp/"
compile() {
  zig build-exe --dep fractional_indexing -Mroot="$tmp/insert.zig" -Mfractional_indexing=src/root.zig -femit-bin="$tmp/insert"
}
check() {
  compile
  "$tmp/insert" >"$tmp/actual"
  printf '%s\n' "$1" | diff -u - "$tmp/actual"
}

check 'a0V'
sed -i 's/"a1"/"a2"/' "$tmp/insert.zig"
check 'a1'
sed -i 's/"a2"/"a0"/' "$tmp/insert.zig"
compile
if "$tmp/insert" >"$tmp/stdout" 2>"$tmp/error"; then
  echo "Equal keys must fail" >&2
  exit 1
fi
test ! -s "$tmp/stdout"
grep -qF 'EqualBounds' "$tmp/error"
cp examples/insert.zig "$tmp/"
check 'a0V'
echo "PASS standalone consumer, edit, equal bounds, restoration"
