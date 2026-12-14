# Workarounds

Changes that must be removed later: patches, overlays, version pins, fixes for upstream bugs, temporary flags. Permanent choices go under Decisions in `docs/architecture.md`.

Mark each code site with one comment line: `WORKAROUND(<slug>): docs/workarounds.md`. `<slug>` is the heading of the entry. Find all sites with `rg 'WORKAROUND\('`.

<!-- Entry format:

## <slug>

- Added: YYYY-MM-DD
- Where: files and symbols
- Why: the problem that the workaround avoids
- Remove when: a condition that you can check, with a link to the upstream issue
- Remove by: the steps to undo it
-->
