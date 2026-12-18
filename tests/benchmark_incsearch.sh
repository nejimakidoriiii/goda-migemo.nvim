#!/usr/bin/env bash
set -euo pipefail

runtime=${1:?Usage: bash tests/benchmark_incsearch.sh /absolute/path/to/goda.vim before-ref [case-filter]}
before=$(git rev-parse --verify "${2:?Specify a baseline revision using standard search options}^{commit}")
filter=${3-}
test -f "$runtime/autoload/goda.vim"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/before"
git archive "$before" lua plugin | tar -x -C "$work/before"
export GODA_BENCH_BEFORE="$work/before" GODA_BENCH_AFTER="$PWD" GODA_BENCH_RUNTIME="$runtime"
export GODA_BENCH_BIN="$work/goda-migemo" GODA_BENCH_DICT="$work/migemo.compact"
go build -o "$GODA_BENCH_BIN" ./cmd/goda-migemo
"$GODA_BENCH_BIN" compact tests/fixtures/migemo.tsv "$GODA_BENCH_DICT"
printf 'Before: %s\nAfter worktree: %s (base %s)\n' "$before" "$PWD" "$(git rev-parse HEAD)"
git status --short
nvim --version | head -n 2
sha256sum tests/fixtures/migemo.tsv "$GODA_BENCH_DICT"
nvim --headless -u NONE -i NONE -l tests/benchmark_incsearch.lua --self-test
nvim --headless -u NONE -i NONE -l tests/benchmark_incsearch.lua "$filter"
