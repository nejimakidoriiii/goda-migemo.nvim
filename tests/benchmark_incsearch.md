# Migemo incremental search benchmark

From the repository root, with Go, Neovim and a local `goda.vim` checkout:

```sh
bash tests/benchmark_incsearch.sh /absolute/path/to/goda.vim "$BASELINE_REF" > incsearch-results.jsonl
```

Set `BASELINE_REF` to a revision that already follows the standard search options. Use the benchmark harness from the corresponding revision when comparing historical versions that require dedicated search settings. The comparison uses the current worktree, including uncommitted files. Record the worktree revision and diff with results. An optional third argument selects case IDs by substring for diagnostics; omit it to run the required matrix. Run on an otherwise idle machine.

Both sides use the same Neovim executable, Go binary built once, dictionary generated from `tests/fixtures/migemo.tsv`, and `goda.vim` checkout. Each sample uses a fresh isolated HOME and XDG configuration, an 80×24 embedded UI, no vimrc or ShaDa, `incsearch` on, `wrapscan` off, and no `c` in `cpoptions`. Both sides set the same colors and vary `hlsearch` as specified by the case.

The matrix includes PC-01–PC-11 and the B-S, B-D and B-X groups in `specs/manual-migemo-incsearch-performance/verification.md`. Rows with identical size, distance, density, direction, highlighting, operation and expression share the same fixture and operation; their IDs are printed together. Near means one line away, far means one quarter of the buffer away, and absent means no matches (density is not applicable). Sparse and dense fixtures keep the distance to the target constant. The dense region extends from the target to the corresponding buffer edge. B-S varies size and distance without other match highlighting; B-D varies density and highlighting at fixed distance. B-X retains the interactions between direction, highlighting, operation and expression at a million lines with dense, near matches.

For Simple cases the measurement harness returns the literal `kana` expression at the conversion boundary. For Migemo cases the real process generates the expression for `toukyou` from the fixed dictionary. Edit replaces the prior `momo` input in the same prompt; Move starts from a preview selected at the center line when a match exists, and from the session origin otherwise. Buffer setup, prompt setup, and initial conversion/RPC startup are outside the timed interval.

Timing starts immediately before sending the input and ends when Neovim flushes the redraw requested after the input barrier. It includes the barrier, polling, and requested redraw costs on both sides, including when the resulting position is unchanged. It does not measure a physical display. The harness verifies the operation, command line, expression, cursor, selected and visible normal highlights, and cancellation; incorrect, unexecuted, or unobserved operations do not enter the statistics.

The output starts with environment metadata, then one JSON record per attempt in before/after order, five times per condition. Summary records contain the valid count, median, minimum and maximum in milliseconds. Disjoint ranges classify improvement or regression; ranges sharing any value are inconclusive. Fewer than five valid measurements on either side fail the run as incomplete; latency itself never determines a CI pass or fail.

For a near case classified as regressed or inconclusive, compare the small and large buffers and the sparse/dense, highlighting, and Edit/Move controls before attributing a cause. In particular, the old Move path prepares the candidate list outside the timed interval. The new Move path runs a native search in the interval, even when it will find nothing. Separate native search timing from the end-to-end time, and record any effect that cannot be isolated instead of treating an overlapping range as an improvement.
