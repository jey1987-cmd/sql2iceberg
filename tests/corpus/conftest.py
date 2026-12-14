"""Fixtures for the SQL corpus: a local Spark session with an Iceberg (Hadoop) catalog holding the seed tables.

Offline only. The Iceberg runtime jar must be a local file: set ICEBERG_JAR, or put the jar in the repo's jars/ folder.
"""
from __future__ import annotations

import glob
import importlib.util
import os
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent / "tools"))

_MISSING = [m for m in ("duckdb", "yaml", "pyarrow") if importlib.util.find_spec(m) is None]
if _MISSING:  # collect nothing, but say so in the report header (not a silent skip)
    collect_ignore = ["test_corpus.py", "test_corpus_pyspark.py"]


def pytest_report_header(config):
    if _MISSING:
        return f"sql2iceberg corpus: NOT collected, missing {', '.join(_MISSING)} (pip install duckdb pyyaml pyarrow)"


CATALOG = "corpus"


def _iceberg_jar() -> str | None:
    jar = os.environ.get("ICEBERG_JAR")
    if jar:
        return jar
    repo = Path(__file__).resolve().parents[2]
    found = sorted(glob.glob(str(repo / "jars" / "iceberg-spark-runtime-*.jar")))
    return found[-1] if found else None


@pytest.fixture(scope="session")
def corpus_spark(tmp_path_factory):
    pyspark_sql = pytest.importorskip("pyspark.sql", reason="Spark corpus tests need: pip install 'pyspark>=3.5,<4.2'")
    jar = _iceberg_jar()
    if not jar or not Path(jar).exists():
        pytest.skip("no local Iceberg runtime jar: set ICEBERG_JAR to iceberg-spark-runtime-*.jar (the corpus runs offline)")
    warehouse = str(tmp_path_factory.mktemp("corpus_warehouse"))
    spark = (
        pyspark_sql.SparkSession.builder.master("local[2]")
        .appName("sql2iceberg-corpus")
        .config("spark.ui.enabled", "false")
        .config("spark.sql.shuffle.partitions", "2")
        .config("spark.sql.session.timeZone", "UTC")
        .config("spark.driver.extraClassPath", str(Path(jar).resolve()))  # local mode: no jar copy step, so no winutils needed on Windows
        .config("spark.sql.extensions", "org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions")
        .config(f"spark.sql.catalog.{CATALOG}", "org.apache.iceberg.spark.SparkCatalog")
        .config(f"spark.sql.catalog.{CATALOG}.type", "hadoop")
        .config(f"spark.sql.catalog.{CATALOG}.warehouse", warehouse)
        .config("spark.sql.defaultCatalog", CATALOG)
        .getOrCreate()
    )
    if spark.conf.get(f"spark.sql.catalog.{CATALOG}", None) is None:
        spark.stop()
        pytest.skip("a Spark session without the corpus catalog already exists; run tests/corpus on its own")
    spark.sparkContext.setLogLevel("ERROR")
    yield spark
    spark.stop()


@pytest.fixture(scope="session")
def seed_domain(corpus_spark):
    """Return seed(domain, size='ci'): load that domain's tables into namespace corpus.<domain>[_full] and USE it."""
    import corpus_lib as L

    loaded: set[tuple[str, str]] = set()

    def seed(domain: str, size: str = "ci"):
        ns = domain if size == "ci" else f"{domain}_{size}"
        if (domain, size) not in loaded:
            if size != "ci" and not (L.data_dir(domain, size) / "checksums.json").exists():
                from generate_data import write

                write(domain, size)
            corpus_spark.sql(f"CREATE NAMESPACE IF NOT EXISTS {CATALOG}.{ns}")
            for f in sorted(L.data_dir(domain, size).glob("*.parquet")):
                corpus_spark.read.parquet(f.as_posix()).writeTo(f"{CATALOG}.{ns}.{f.stem}").using("iceberg").createOrReplace()
            loaded.add((domain, size))
        corpus_spark.sql(f"USE {CATALOG}.{ns}")
        return corpus_spark

    return seed


def pytest_collection_modifyitems(config, items):
    """Full-size runs only when asked for: pytest -m corpus_full"""
    if "corpus_full" in (config.option.markexpr or ""):
        return
    keep, drop = [], []
    for item in items:
        (drop if "corpus_full" in item.keywords else keep).append(item)
    if drop:
        config.hook.pytest_deselected(items=drop)
        items[:] = keep
