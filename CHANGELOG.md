# Release notes

## 0.1.0

- Generate individual positions and bounded batches with Zig 0.17.1.
- Compare against the CC0-1.0 fractional-indexing 3.4.0 reference and
  replay two versions of the TanStack DB incremental view operator.
- Reject unknown digits explicitly. Check the reserved lower boundary
  with `validate` before persisting a generated key.
