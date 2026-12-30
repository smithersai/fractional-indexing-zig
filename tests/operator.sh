#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
zig build-exe --dep fractional_indexing -Mroot=tests/keys.zig \
    -Mfractional_indexing=src/root.zig -femit-bin="$tmp/keys"

for version in 0.1.18 0.2.0; do
  mkdir "$tmp/$version"
  cp tests/{adapter,operator}.mjs "$tmp/$version/"
  (
    cd "$tmp/$version"
    printf '{"name":"order-replay","private":true}\n' >package.json
    npm install --ignore-scripts --no-audit --no-fund --save-exact \
      fractional-indexing@3.4.0 "@tanstack/db-ivm@$version" typescript@5.9.3
    node - "$version" <<'JS'
const assert = require("node:assert/strict")
const lock = require("./package-lock.json").packages
const integrity = {
  "0.1.18": "sha512-+pZJiRKdoKRM5Epq9T7otD9ZJl82pRFauo7LKuJGrarjVKQ7r+QQlPe3kGdN9LEKSnuNGIWjX9OOY4M8kH4eLw==",
  "0.2.0": "sha512-AuMuGzVdWR5qzJPRYajmrUp95vMo0duvMZ0zBjMOvaI9rkh2GHZWCsJ/p7s81UN4Lep6HHJjahnYUF+XVL0+AQ==",
}
assert.equal(lock["node_modules/@tanstack/db-ivm"].integrity, integrity[process.argv[2]])
assert.equal(lock["node_modules/fractional-indexing"].integrity,
  "sha512-8J3glhz2rrpKG6KmI7wmJo3zH1VjeOpN+vTJSw1fOyO+Viqq3zX6/5NGh6oaZB2qIAYdOYuu5Dz9xp4faOO0Pg==")
assert.equal(lock["node_modules/typescript"].integrity,
  "sha512-jl1vZzPDinLr9eUt3J/t7V6FgNEw9QjvBPdysz9KfQDD41fQrC2Y4vKQdiaUpFT4bXlb1RHhLpp8wtm6M5TgSw==")
console.log("Verified @tanstack/db-ivm", process.argv[2])
JS
    node operator.mjs record
    "$tmp/keys" <bounds.json >answers.json
    node operator.mjs replay
    node operator.mjs mutant
  )
done
