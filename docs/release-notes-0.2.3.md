## sql2iceberg 0.2.3

```bash
pip install --upgrade "sql2iceberg>=0.2.3"
```

### Fixed
- `TO_CHAR(col, 'YYYY-MM')` and `TO_VARCHAR(col, fmt)` on a column of unknown type no longer lose the format. Before, the output was
  `CAST(col AS STRING)`, so a query that grouped by the formatted month grouped by the full timestamp instead (1,468 groups instead of 55
  in one test). A date/time format model (`YYYY`, `YY`, `MM`, `DD`, `HH24`, `HH12` with `AM`/`PM`, `MI`, `SS`, `FF1`..`FF9`, separators,
  quoted text) is now converted to Spark `DATE_FORMAT` with the matching pattern, for every source dialect.
- Number formats (`'999.99'`) and elements that cannot be mapped safely (month and day names, plain `HH`, time zone elements, `FF` without
  a digit) are still converted to a plain cast and reported as DROPPED, so they are never silent.

### Added (tests only, not part of the installed package)
- A synthetic SQL corpus under `tests/corpus`: four business domains (retail, finance, logistics, healthcare claims), 42 Snowflake
  cases, hand-written DuckDB oracles, seeded data generators. It found the `TO_CHAR` defect above. Expected results come from DuckDB and
  documented Snowflake behavior; no query was run on a real Snowflake account. See `tests/corpus/README.md`.

**Full changelog:** https://github.com/jey1987-cmd/sql2iceberg/blob/main/CHANGELOG.md
