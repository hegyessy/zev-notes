In Chapter 1 you opened a single note on your computer. Now give two writers the same HTTPS address, change a note together and replace the running app. Can both writers still open their bookmark and edit?

Continue in `folio/` after [the database exercise](/docs/folio-operations). Compare your files with [chapter 14](https://github.com/hegyessy/zev-notes/tree/chapter-14). Use disposable data. This exercise creates a paid service and disk. You can build the release locally before deciding whether to pay for hosting.

## Build a release {#release}

Stop the local server and open a fresh terminal without the database settings from Chapter 13. Leave the PostgreSQL copy alone. This service starts with a new SQLite database on its own disk.

An **OTP release** bundles the compiled application, its dependencies and the Erlang runtime. The server can run it without installing development tools. Create this module to prepare the database before any web requests arrive.

@snippet folio_deploy_release "src/folio_release.erl"

`setup/0` takes zero arguments. It opens the database, applies pending schema changes and closes the connection even when setup fails. A transaction creates both accounts together. A failed second account rolls back the first. On a later boot, existing passwords must match if supplied. With both variables absent, the accounts stay as they are.

Replace the app and sign-in modules. The local app listens on loopback. On Render, Ze’ev reads `PORT` and uses the exact public HTTPS **origin** (scheme, host and optional port) for browser sessions. The health route sits outside the browser group so probes do not create sessions.

@snippet folio_deploy_app "src/folio.erl"

@snippet folio_deploy_auth "src/folio_auth.erl"

`register/2` gives one process a local name. While that process checks a password, another sign-in attempt gets HTTP 429. One persistent client can keep the slot busy. Add rate limits at the public entrance before wider use.

Add this test file alongside the earlier tests. Run `bin/zev build` and `bin/zev test`. Expect eighteen passing tests. Then build the release.

@snippet folio_deploy_tests "test/folio_release_tests.erl"

@snippet folio_deploy_build "Terminal · folio" terminal

Look for `_build/prod/rel/folio/bin/folio`. Keep the generated files out of Git.

## Pack the Linux image {#image}

Render needs a Linux build. A **container image** packages a filesystem and a startup command. Create these three files. The first limits what the build can see. Check that your source, configuration and public assets contain no private files.

@snippet folio_deploy_ignore ".dockerignore"

@snippet folio_deploy_image "Dockerfile"

The first stage compiles the locked packages. The second copies the finished release into a smaller system. The launcher checks for the disk, changes to a user with limited permissions and runs the bundled Erlang runtime once for setup. It removes the password variables before starting the web server in the foreground so the host can stop it cleanly.

@snippet folio_deploy_start "bin/render"

<details class="explainer"><summary>Why check for a mount if the directory exists?</summary><p>A mount connects a separate disk to a directory. An ordinary directory can look identical and still disappear on the next deployment. Refusing to start makes that mistake visible before a writer saves anything.</p></details>

## Start the service {#deploy}

A Render **Blueprint** describes the resources to create. Add this file at the repository root.

@snippet folio_deploy_blueprint "render.yaml"

1. Commit the displayed files, `rebar.config`, `rebar.lock` and your existing app source to a reviewed branch in your own Git repository. Exclude `data/`, backups, local settings, keys, passwords and crash dumps. Review the staged files and history before pushing.
2. In Render choose **New**, then **Blueprint**. Connect that branch and select `render.yaml`. Turn off automatic sync. Check the [current price](https://render.com/pricing) and confirm one web service with one 1 GB [persistent disk](https://render.com/docs/disks) at `/var/data` before applying. Keep one instance. A deployment pauses service while the old process releases the disk.
3. Open the assigned HTTPS address with `/healthz` appended. Expect `ok`. Even an empty table can answer a query. A failed database read gives 503. Check disk space, setup and the connection pool if it persists.
4. Generate two different passwords of at least 24 random characters in a password manager. In **Environment**, set `FOLIO_OWNER_PASSWORD` and `FOLIO_LEE_PASSWORD` together. Save and deploy. Leave Render’s `PORT` and `RENDER_EXTERNAL_URL` alone. Never put a password in a command, Dockerfile, URL or screenshot. If you see “Check the disk, schema and writer configuration”, confirm the mount and both passwords. They must differ, have at least 15 characters each and match any existing accounts.
5. Sign in as `owner` and `lee` in separate browser profiles. After both succeed, remove both password variables together and deploy again. Sign in with the same passwords. The disk now holds the hashes. These settings cannot reset a password.

## Edit through the proxy {#check}

Render’s [reverse proxy](/docs/https-deployment) accepts encrypted requests and forwards HTTP to the service. Keep that listener on a trusted network. Check for a Secure, HttpOnly cookie. Keep request metadata private. The host may record URLs even with application request logging disabled.

- As owner, open **Sharing**, invite lee as an editor and save a note with two lines. As lee, accept the invitation and open the same editor in the owner’s notebook.
- Look for both names. In the browser network panel, find a POST with a streaming `text/event-stream` response. Live carries the changes from the Channels presence helper. This app needs no separate socket route.
- Change the first line as owner and the second as lee. Wait for both changes to appear in both windows. Reload, compare and bookmark the editors. Attach a small sample file and check that lee can download it.

If the names never appear, preserve Host, Origin, cookies, CSRF headers and request bodies. Allow long-lived POST responses. Disable buffering, caching and automatic write retries. Keep the proxy idle timeout longer than the stream heartbeat. If you add a Channels WebSocket endpoint, also forward upgrade requests over WSS.

## Restart and upgrade {#upgrade}

Stop typing and wait for saves. Restart the service. Expect to sign in again because sessions and presence live in memory. Use both bookmarks, check the attachment and version history, then edit again.

Record the working commit and deployment. Change a visible line of text in a template, run the tests, commit and push. Deploy the reviewed commit manually. Check the new wording, `/healthz`, both saved edits and another round of changes. Watch disk usage as attachments and versions accumulate.

For this template change, roll back to the previous successful deploy in **Events**. The wording reverts. The latest edits should remain. A rollback changes the running code and leaves the disk in place. Before changing a schema, stop writes and test a consistent offline backup and isolated restore. If an older release cannot read the new data, keep traffic stopped and restore matching code and data together. Recheck credentials and sharing grants. Use a fresh disposable disk if you cannot verify a backup.

When finished, delete the disposable service and disk to stop billing. Check retention for logs and snapshots and clear site data in both browser profiles.
