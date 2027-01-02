# Move Folio to PostgreSQL

Use the chapter 13 code with an existing chapter 12 notebook. Work in the app directory. Keep the default SQLite workflow until the move step.

## Choose the database

Use a disposable notebook containing a few sample notes, two writers and at least one small attachment. Keep the original file so you can compare the download. As the owner, edit a note twice and check **Version history**. Finish or cancel all uploads. Let abandoned transfers expire and wait for cleanup. Close other editors and stop the server with `q().`.

You need Python 3.10 or later, the PostgreSQL command-line tools and a TLS-enabled PostgreSQL server. Use matching client and server versions or a compatible newer client. Ask the database operator for two empty UTF-8 databases named `notebook` and `notebook_check`, a dedicated login `folio` with permission to create a schema in each, and the trusted CA certificate. A **schema** is a namespace for tables. Keep these databases isolated from other writers. Use a dedicated test role without administrator privileges.

Back up the stopped SQLite database. Keep the original SQLite settings for this step. Run `umask 077` and then `bin/zev db backup "$HOME/folio-source" --offline` in the app directory. Use a new folder. This produces `$HOME/folio-source/database.sqlite3`. Protect it like the live notebook. It includes notes, attachments and password hashes. Leave the original database untouched.

## Move a copy

Run `bin/zev build` and `bin/zev test` in the app directory. Expect fifteen passing tests. The tests use temporary SQLite databases. They also check the PostgreSQL settings without connecting.

Use a clean terminal in the app directory. Have a secret manager supply `PGPASSWORD` to the process. Keep passwords out of commands, shell history, source control and logs. Adjust the following host, port and CA path to match your test server. Use one DNS name matching its certificate.

```sh
unset ZEV_DATABASE PGHOSTADDR PGSERVICE PGOPTIONS
export FOLIO_DB=postgres
export PGHOST=localhost PGPORT=5432 PGUSER=folio PGDATABASE=notebook
export PGSSLMODE=verify-full PGGSSENCMODE=disable
export PGSSLROOTCERT="$HOME/folio-ca.pem"
```

**TLS** encrypts the connection. The CA certificate lets the client check who signed the server certificate. Both the application and the command-line tools also check the server name. Stop if either check fails. Correct the hostname, clock or trust chain and try again with verification enabled.

Run these commands one at a time. Stop at the first error. Create the schema only in the empty destination. Ze’ev creates the target tables and its own schema journal. Expect **Schema is up to date**. Skip seeding.

```sh
psql -X -v ON_ERROR_STOP=1 -c 'CREATE SCHEMA folio'
bin/zev db setup --offline
bin/zev db status --offline
python3 bin/import_sqlite.py "$HOME/folio-source/database.sqlite3"
```

The importer reads a consistent snapshot of the backup. PostgreSQL’s `COPY` command streams rows into the seven empty tables. The script takes exclusive locks and copies parents before children so each reference has a target. It keeps IDs, revision tokens, password hashes, tags, sharing, history and file parts. It restarts each identity counter above previous IDs, including deleted rows. A late error before commit rolls the transaction back. A lost reply to the commit leaves the outcome uncertain. Inspect the destination before retrying.

Expect **Imported seven tables**. Start one instance with `bin/zev server --port 4000 --no-reload`. Sign in, search for a known note, check its history and sharing, then compare an attachment with the original using `cmp`. No output and exit status zero means the files match. Stop the server. Keep normal writers out until you verify the backup.

To roll back before accepting new writes, stop the app, unset `FOLIO_DB` and the PostgreSQL settings, restore your original `ZEV_DATABASE` selection and restart against the untouched file. After accepting writes, going back to that file would lose them. Freeze writes, preserve both databases and reconcile or restore a current PostgreSQL backup before reopening.

## Restore in isolation

Still targeting `notebook`, make a private custom-format archive. Stay in this terminal so the shell remembers its directory. Check the exit status of each command.

```sh
umask 077
backup=$(mktemp -d)
pg_dump --format=custom --file="$backup/notebook.dump"
```

Switch to the separate empty `notebook_check` database. Verify the name before you run the restore. Use only your own trusted archive. The restore runs in one transaction under the test login. It omits the original owners and grants. Real recovery also requires role and grant provisioning.

```sh
export PGDATABASE=notebook_check
pg_restore --single-transaction --no-owner --no-privileges --dbname="$PGDATABASE" "$backup/notebook.dump"
bin/zev db status --offline
bin/zev server --port 4001 --no-reload
```

At `http://127.0.0.1:4001/`, sign in again. Compare the note, tags, earlier versions and downloaded bytes. Check the second writer’s access. Add a sentence and wait for **Saved**, then reload. Run the read probe below before stopping the test server. Then stop it and run `export PGDATABASE=notebook`. Reopen the source on port 4000. The new sentence should be absent there.

This exercise gives you one point in time. Keep encrypted copies off the database host, record the last successful backup and rehearse restores regularly. Measure the time to usable recovery and the amount of work at risk since the last backup. A temporary directory only serves this rehearsal.

## Measure and respond

With the restored app running on port 4001, use another terminal in the app directory. Run `python3 bin/read_probe.py 4001` and enter the disposable owner password at the prompt. The probe signs in once and requests the notebook index 80 times using eight threads. A status of zero means a request failed before returning HTTP. The 95th percentile is the 76th duration after sorting these 80 measurements.

One local run on PostgreSQL 17 with four notes and a 3 MiB attachment returned 80 successful responses with a 95th percentile of 6.7 ms. That measures the index for one signed-in reader. File downloads, simultaneous writers and network latency need separate measurements.

Run one Folio process with one pooled connection. This serializes writes that check permissions and attachment counts. A larger pool or second instance would require new concurrency controls and shared sessions. The pool accepts up to 128 waiters. Note requests wait up to 500 ms for a connection. A lease lasts up to five seconds. The adapter sets a 500 ms lock timeout and a five-second statement timeout. Downloads assemble a file in memory, up to 8 MiB by default. Keep room for concurrent downloads and Base64 storage overhead.

- Track response times, 503 counts, disk space, backup age and attachment cleanup warnings. Inspect idle and borrowed connections with `zev_pool:status(folio_notes).` in the running Erlang shell. Check `zev_pool:retirements(folio_notes).` for failed starts and expired leases. Investigate slow queries and locks before changing limits.
- In a disposable environment, stop only the test database while editing. Expect a 503 on a notebook read and a paused save. Keep a local copy. Restart the database, wait for the pool to reconnect and compare the saved note before retrying. A dropped response may hide a successful commit.
- Log route patterns, durations, status codes and counts. Exclude raw URLs, request bodies, SQL values, credentials, cookies, filenames, crash dumps and raw supervisor events. Keep database error statements and parameter logging off for sensitive data. The importer hides driver diagnostics because failed rows can contain private text.

Stop the test servers. Before reopening a real restore, check accounts and sharing grants. A backup can bring back an old password or access you revoked later. Set a retention period because deleted text can survive in backups. After verification, have the operator remove the isolated rehearsal database and remove the disposable dump from `$backup` before closing the shell. Keep the original backup protected and release temporary credentials.
