# Prior art for SQL dialect translation corpora

Checked 2026-12-13 against each project's repository page or paper abstract. "Not stated" means the page I read did not say; it does not mean the answer is no.

| Project | Directions | Iceberg writes or SELECT only | Data / code license | How results are checked |
|---|---|---|---|---|
| PARROT (NeurIPS 2025, arXiv 2509.23338) | Many source/target pairs over 22 systems incl. Snowflake, Hive, Trino, DuckDB; pair list not stated | Not stated; Iceberg not mentioned | Repo MIT; paper CC BY 4.0 | Syntax validity, plus result equivalence "when data available" |
| CrackSQL (SIGMOD 2025, arXiv 2504.00882) | PostgreSQL, MySQL, Oracle (LLM mode); SQLGlot rules for more | Not stated | MIT | Executable on target (Acc_EX); identical result including order (Acc_RES) |
| UniQL (arXiv 2606.08018) | Text-to-SQL benchmark over 16 dialects; translation is only a build step | Not stated | Paper CC BY 4.0; data repo license not checked | Execution-guided verification plus human validation |
| DLBench (ASE 2025) | Seven DBMSs (BIRDTRANS, BUTTERTRANS) per search snippets | Not verified | Not verified | Argues string match is insufficient; details not verified (PDF text could not be extracted) |
| RISE (ICSE 2026, arXiv 2601.05579) | PostgreSQL to MySQL and Oracle; TPC-DS, SQLProcBench | Not stated | Not verified | Accuracy of translated queries; TPC-DS variant adapted by the authors |
| SQLGlot tests | 30+ dialects | Transpiler, not a validator | MIT | Test comparison method not verified (test files not read) |
| SQL2SQLBench, Chameleon | Not found | | | Not verified: I found no source under these names; they may be mis-named |

## How this corpus differs

- Target is Spark SQL and Apache Iceberg tables, including converted PySpark code, not only SQL text.
- Domain data (retail, finance, logistics, healthcare claims) with planted edge cases, not text-to-SQL schemas.
- Every case has a hand-written DuckDB oracle and a stored expected result, so a conversion is judged by what it returns.
- Cases are plain files that users can copy as a template for their own SQL.
