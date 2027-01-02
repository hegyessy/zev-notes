# Deploy a disposable notebook

Use sample text and two test accounts. This is a paid, single-instance rehearsal. Keep real notebooks off this service. The host can see environment variables and request metadata, including URLs. Avoid personal information in titles, searches and files. Restrict dashboard and log access. Keep passwords, data, backups, cookies and crash reports out of Git, build arguments, shell history and shared logs.

## Build and install

1. In a clean checkout of the reviewed revision, run `bin/zev build`, `bin/zev test` and `rebar3 as prod release`. Expect `_build/prod/rel/folio/bin/folio`. The Dockerfile builds a Linux release with the locked packages and bundled runtime. Check `.dockerignore` and the files under src, priv and config before pushing. Only commit source and public assets.
2. In Render, create a Blueprint from your Git repository and reviewed branch with `render.yaml`. Disable automatic Blueprint sync. Check the plan before applying. It should create one small Oregon web service and a 1 GB persistent disk at `/var/data`. Leave automatic deploys off. Expect a pause during each deployment. A single process owns presence, sessions and the SQLite pool. Never overlap writers or add replicas.
3. Render sets `PORT` and `RENDER_EXTERNAL_URL`. Use the assigned HTTPS URL exactly, without a trailing slash. Keep the HTTP listener on the trusted service network. Render terminates TLS. The launcher requires the mount, drops privileges and opens `/var/data/folio.sqlite3` before serving. It forces SQLite even if your local [PostgreSQL exercise](OPERATIONS.md) used another database. It imports nothing.
4. First boot creates empty tables. Check `/healthz` for HTTP 200 and `ok`. A successful writer lookup includes finding no rows. A failed database read returns 503. Check the disk, schema, free space and pool if unhealthy.
5. Generate two distinct random passwords in a password manager (at least 24 random characters each). In the service Environment panel set `FOLIO_OWNER_PASSWORD` and `FOLIO_LEE_PASSWORD` together. Save and deploy. These create `owner` and `lee` in one transaction. Providing only one, invalid values or a mismatch with an existing account stops startup. If the log says “Check the disk, schema and writer configuration”, check the mount, schema and both values. Use distinct passwords of at least 15 characters matching any existing accounts. After verifying both logins, remove both variables together and redeploy. The hashes stay on disk. Changing variables cannot rotate or recover passwords.
6. Keep `FOLIO_FILE_MIB` at 8 or choose 1 to 32. Allow the app’s 1 MiB form requests and chunked file transfer requests through the proxy. Set storage alerts. Stop before the disk fills.

## Verify the proxy and the data

Use separate browser profiles. Check HTTPS and a Secure, HttpOnly session cookie. Invite lee from Sharing as an editor and accept in the other profile. Save a two-line note as owner. Open the same editor from owner’s notebook as lee. Look for both names. Edit different lines at once, wait for both changes and reload both pages. Attach a tiny file and compare the download.

Preserve Host, Origin, cookies, CSRF headers and POST bodies. Disable caching, response buffering and retries of writes. Allow long-lived streaming POST responses with `text/event-stream` and an idle timeout longer than the heartbeat. Watch for incremental events in browser developer tools. Live carries presence from the Channels helper over this stream. Folio exposes no WebSocket route. A separate Channels socket would also need WebSocket upgrades over WSS. Do not infer the public origin from forwarding headers. Add edge rate limits before wider use. Folio only bounds concurrent password checks and returns 429 when busy. One persistent client can keep both writers from signing in.

## Restart, upgrade and roll back

Save changes and stop editing. Restart the service. Sign in again and verify the bookmark, file, history and another edit by each writer. Sessions and presence start empty. Keep the previous successful deploy ID and Git commit. For a compatible upgrade, deploy the next reviewed commit manually on the same service and repeat these checks.

Before a schema change, stop writes, make a consistent SQLite backup and test an isolated restore as described in [operations](OPERATIONS.md). Never copy a running database file alone. Render mounts the disk at runtime, so setup runs before the listener on each boot. If you cannot make and verify an offline backup, use a fresh disposable service for incompatible changes.

For a compatible rollback, select the previous successful deploy in Events and roll back. Recheck health, both logins and the edits. A code rollback leaves the disk and current environment in place. For incompatible data, keep traffic stopped, preserve the failed state and restore a verified matching database and code together. Recheck access grants and credentials before reopening. Delete the disposable service and disk when finished to stop billing. Check the host’s snapshot and log retention policy for remaining copies. Clear browser site data in both profiles.
