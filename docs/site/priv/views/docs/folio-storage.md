Save a note, stop the server and follow the same bookmark tomorrow. The pages and forms stay the same. This time SQLite keeps the notes in a file.

Continue from [Write and edit notes](/docs/folio-writing). Before stopping chapter 3, copy any text you want to keep. The old process forgets its contents when it stops. You can paste that text into a new note at the end of this chapter.

## Add SQLite {#sqlite}

Stop the server with `q().`. Work in `folio/` with Make and a C compiler installed for the SQLite driver. Use a fresh project database. In a new Bash or Zsh terminal, run `unset ZEV_DATABASE` so this exercise uses the project’s own file. Keep using sample text. Anyone who can reach the app can still read or change every note.

@snippet folio_data "Terminal · folio/" terminal

Keep the changes to `rebar.config` and `src/folio.app.src`. They bring in Ze’ev Store and its SQLite adapter. You can compare the finished project with [chapter 4](https://github.com/hegyessy/zev-notes/tree/chapter-04).

## Describe one note {#model}

Create a [model](/docs/models). Its schema describes the table that will hold your notes. Each field names a column.

@snippet folio_model "src/folio_note.erl"

The unique slug keeps two notes from sharing a bookmark. Store supplies a numeric ID and a revision for each row. The date is the label you see in the notebook. The separate `modified` number puts recent saves first, even when two notes have the same date.

## Keep the revision check {#revisions}

Replace the in-memory process with these functions. Keep `src/folio_samples.erl` for the optional examples.

@snippet folio_store "src/folio_notes.erl"

Follow one save through `change/3`. First, the revision sent by the form must match the row we just read. Then Store checks that row’s revision again as SQLite writes. If another writer saves between those two steps, the second check protects their work. Deletion follows the same rule.

<details class="explainer"><summary>Read the pattern match</summary><p>In <code>change/3</code>, the argument <code>Revision</code> already has a value. Using that name inside the map pattern asks Erlang to match the same value. The map under <code>'__meta__'</code> holds details about the saved record. In <code>seed/3</code>, the <code>?=</code> expression continues on a match and returns the unexpected result on failure. That lets the seed command undo the whole batch.</p></details>

Replace the app module. The offline commands call `database/0`. At startup, `children/0` asks the supervisor to start a [pool](/docs/state) with the same settings. Here the pool lends out one database connection at a time. Each call to `run/1` can wait up to half a second for its turn.

@snippet folio_storage_app "src/folio.erl"

The form now checks that the text can be stored, including rejecting null characters. An empty note body still works. The editor keeps a draft if a save is unconfirmed. Check the notebook before trying again because the write may have reached disk.

## Test in a separate file {#test}

Replace the test module. Each test creates a directory of its own and removes it in the `after` block, even if an assertion fails. Neither test opens your notebook.

@snippet folio_storage_tests "test/folio_tests.erl"

Run `bin/zev build` and then `bin/zev test`. Expect two tests to pass. The storage test opens the same note through two connections. Only the first version can be saved. It then changes the title inside a **transaction**, a group of operations that succeed or fail together. Returning `{error, cancel}` rolls back the change. Reopening the file proves that the title is still “Saved”.

## Reopen a bookmark {#restart}

With the server stopped, prepare the database. A **migration** changes the tables to match the model. Here it creates the notes table. The second command should report “Schema is up to date.”

@snippet folio_setup "Terminal · folio/" terminal

The last command adds the three samples. Skip it for an empty notebook. Running it again keeps edits and restores missing samples. Ordinary startup never restores a deleted note.

The default file is `data/folio.sqlite3` inside the project. The earlier `bin/zev add data` command makes sure `/data/` is in `.gitignore`, keeping the file and its SQLite side files out of Git. Keep any custom database outside the public files and out of version control. To store it elsewhere, set `ZEV_DATABASE` to the same absolute file path for setup, status, seeding and every server start. An unset or empty value selects the default. If you see a different notebook, check the path before writing anything.

1. Run `bin/zev server --port 4000 --no-reload`. Open [Folio](http://127.0.0.1:4000/) and choose **New note**.
2. Enter a title and two lines. Save and bookmark the resulting address.
3. Stop with `q().`. Run the same server command again and open the bookmark. Expect your title and both lines.
4. Repeat the [two-tab exercise](/docs/folio-writing#check). Check that the second draft stays visible. After the exercise’s final deletion, restart without seeding and try its bookmark again. Expect the missing page.

For a copy you can restore later, read about [database backups](/docs/database-operations).

Continue with [Read and preview Markdown](/docs/folio-markdown) to format the saved text.
