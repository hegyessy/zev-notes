Give each member a saved name and let a page read it after a restart. A **store** is the handle your Erlang code passes to a database operation. A supervised pool lends one to a request and takes it back when the request finishes.

## Add it {#add}

The [Fieldnotes tutorial](/docs/fieldnotes-records) generates the model, database module and pages together. To wire storage by hand, use OTP 28 or newer and a C compiler. From your projects folder, run `zev new your_app`, then `cd your_app` and `bin/zev add data`. The last command adds the two dependencies and runtime applications shown below. Edit these two entries yourself only for a manual install.

@snippet database_setup_dependency "rebar.config · inside deps"
@snippet database_setup_applications "src/your_app.app.src · applications entry"

Declare the model and choose the database file.

@snippet database_setup_member "src/your_app_member.erl"
@snippet database_setup_module "src/your_app_db.erl"

In `src/your_app.erl`, keep `routes/0` and add `database/0` and `children/0` to the export list. Replace the generated `config/0` with these three functions. Offline commands use `database/0`. `children/0` tells the supervisor to start the pool. The middleware in `config/0` makes the borrowed store available as `#{store := Store}` in each handler.

@snippet database_setup_middleware "src/your_app.erl · application callbacks"

## Use it {#use}

From `your_app/`, leave `ZEV_DATABASE` unset and build the app. With the server stopped, inspect the proposed table, apply the change and check again.

@snippet database_setup_prepare "Terminal · your_app/" terminal
@snippet database_setup_initialize "Terminal · your_app/" terminal

Expect `{create,members}`, then `Schema is up to date.` The default file is `data/development.sqlite3`. Start the server and try [saving a member](/docs/records#use) at the Erlang prompt.

@snippet database_setup_start "Terminal · your_app/" terminal

## Limits {#limits}

Connections open in the background. At the Erlang prompt, `zev_pool:status(your_app_db).` should eventually show `{ok, #{idle => 1, borrowed => 0}}` between requests. If it reports `{error, {migration_required, Steps}}`, stop the app with `q().`, review the plan and run the offline setup above. Startup checks the schema without changing it. A misspelled `adapter` stops the app from starting with `{adapter_unavailable, Name}`. `{error, {driver_unavailable, Module}}` means the adapter's database driver is missing from the build. Neither error shows the connection options. For a release, set `ZEV_DATABASE` to the same absolute filename for setup and startup.

`zev_pool:run/2` returns `{error, busy}` immediately when every connection is borrowed. By default the pool has one connection. The middleware above turns a pool error into HTTP 503. Keep the work short and use the handle only in the calling process. The lease ends when the callback returns. After five seconds by default, the pool retires an overdue connection even if the caller is still running.

For brief bursts of requests, `zev_pool:run(your_app_db, #{wait => 50}, Fun)` waits up to 50 milliseconds for a free connection. Up to 128 callers can queue in arrival order. A full queue or expired wait returns `{error, busy}`. Startup errors return immediately. The lease has its own timeout. If permissions can change while you wait, check them inside the callback before reading or writing the record. The pool calls `Fun` at most once, and `Fun` can itself return `{error, busy}`. A `zev_store:transaction/2` that returns `{error, busy}` was rolled back and saved nothing. `{error, unavailable}` means the connection was lost, so a write may have been saved. Check the saved state before retrying a write.

For [a Live search](/docs/live-components#slow-reads), let an obsolete read return its connection while the component accepts new input. If the borrower dies, the pool retires that connection and opens a replacement. Repeatedly killing borrowers can leave the next search without a connection.

## Go further {#next}

Try [saving a notebook in SQLite](/docs/folio-storage). Learn about [schema changes and backups](/docs/database-operations), [models](/docs/models) and [PostgreSQL](/docs/postgresql).
