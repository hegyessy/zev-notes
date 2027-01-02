"""Import an offline chapter 12 backup into empty Folio tables."""
import os
from pathlib import Path
import sqlite3
import subprocess
import sys

# Fixed identifiers only. Copy parents before their children.
TABLES = {
    "writers": "id revision password_hash username",
    "memberships": "id revision book expires member pair role",
    "notes": "id revision body date modified owner slug title",
    "note_tags": "id revision name note_id",
    "note_history": "id revision body date note_id tag_text title",
    "attachments": "id revision expires filename note_id received token total writer",
    "file_parts": "id revision content file_id position",
}


def field(value):
    if not isinstance(value, (int, str)) or "\0" in str(value):
        raise ValueError()
    return (str(value).replace("\\", "\\\\").replace("\t", "\\t")
            .replace("\n", "\\n").replace("\r", "\\r"))


def transfer(source, send):
    send("BEGIN;")
    send("SET LOCAL lock_timeout = '5s';")
    send("SET LOCAL search_path = pg_catalog;")
    send("SET LOCAL client_min_messages = warning;")
    for table in TABLES:
        send(f"LOCK TABLE folio.{table} IN ACCESS EXCLUSIVE MODE;")
        send(f"DO $$ BEGIN IF EXISTS (SELECT FROM folio.{table}) THEN "
             "RAISE EXCEPTION 'Destination is not empty'; END IF; END $$;")
    for table, names in TABLES.items():
        columns = names.split()
        actual = [row[1] for row in source.execute(f"PRAGMA table_info({table})")]
        if actual != columns:
            raise ValueError()
        quoted = ", ".join(f'"{col}"' for col in columns)
        send(f"COPY folio.{table} ({quoted}) FROM STDIN;")
        count = 0
        high = 0
        for row in source.execute(f"SELECT * FROM {table} ORDER BY id"):
            send("\t".join(map(field, row)))
            high = row[0]
            count += 1
        send("\\.")
        seq = source.execute("SELECT seq FROM sqlite_sequence WHERE name=?", (table,)).fetchone()
        start = max(high, int(seq[0]) if seq else 0) + 1
        send(f'ALTER TABLE folio.{table} ALTER COLUMN id RESTART WITH {start};')
        send(f"DO $$ BEGIN IF (SELECT count(*) FROM folio.{table}) <> {count} THEN "
             "RAISE EXCEPTION 'Count mismatch'; END IF; END $$;")
    send("COMMIT;")


def main():
    required = ("PGHOST", "PGPORT", "PGUSER", "PGPASSWORD", "PGDATABASE", "PGSSLROOTCERT")
    if (len(sys.argv) != 2 or os.getenv("FOLIO_DB") != "postgres"
            or os.getenv("PGSSLMODE") != "verify-full" or os.getenv("ZEV_DATABASE")
            or not all(os.getenv(key) for key in required)
            or any(c in os.environ["PGHOST"] for c in "/,@")
            or not os.environ["PGPORT"].isascii() or not os.environ["PGPORT"].isdigit()):
        sys.exit("Set verified PostgreSQL options and pass one SQLite backup path.")
    env = {key: os.environ[key] for key in required}
    env.update(PATH=os.environ["PATH"], PGCLIENTENCODING="UTF8", PGSSLMODE="verify-full",
               PGCONNECT_TIMEOUT="5", PGGSSENCMODE="disable")
    try:
        source = sqlite3.connect(Path(sys.argv[1]).resolve().as_uri() + "?mode=ro", uri=True)
    except sqlite3.Error:
        sys.exit("Cannot read the SQLite backup. No import attempted.")
    source.execute("BEGIN")
    if (source.execute("PRAGMA integrity_check").fetchall() != [("ok",)]
            or source.execute("PRAGMA foreign_key_check").fetchone()
            or source.execute("SELECT 1 FROM attachments WHERE expires <> 0").fetchone()):
        sys.exit("Check source integrity and finish or expire pending transfers.")
    # A failed import can include private COPY data in diagnostics.
    with subprocess.Popen(["psql", "-Xqw", "-v", "ON_ERROR_STOP=1"], env=env,
                          stdin=subprocess.PIPE, stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL, text=True, encoding="utf-8") as db:
        try:
            transfer(source, lambda line: db.stdin.write(line + "\n"))
        except ValueError:
            sys.exit("Unexpected SQLite columns or values. Stopped before commit.")
        db.stdin.close()
        if db.wait() != 0:
            raise ValueError()
    print("Imported seven tables. Verify the notebook before allowing writes.")


if __name__ == "__main__":
    try:
        main()
    except Exception:
        sys.exit("Import unconfirmed. Inspect the isolated target before any retry.")
